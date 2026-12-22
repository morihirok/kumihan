"""Run only the repository's trusted synthetic corpus."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

from cases import cases

ROOT = Path("tmp/compatibility")
CORPUS = os.getenv("CORPUS", "core")
if CORPUS == "expanded":
    from expanded import expanded_cases as cases
    ROOT = ROOT / "phase9"
elif CORPUS == "tables":
    from tables import table_cases as cases, measure_edges
    ROOT = ROOT / "phase11"
elif CORPUS == "pagination":
    from pagination import pagination_cases as cases
    ROOT = ROOT / "phase12"
elif CORPUS != "core":
    sys.exit("CORPUS must be core, expanded, tables or pagination")
FONT = Path(os.getenv("FONT", "tmp/ZenKakuGothicNew-Regular.ttf"))
ENGINES = ("chromium", "wkhtmltopdf")


def dump(path, data):
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps(data, indent=2, ensure_ascii=False))
    temp.replace(path)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def audit_key():
    files = ["audit.py"]
    if CORPUS == "pagination":
        files.extend(["pagination_audit.py", "table_quality.py"])
    return digest(b"".join((Path("benchmark") / name).read_bytes() for name in files))


def inputs():
    return {"cases": digest(json.dumps(cases()).encode()), "font": digest(FONT.read_bytes()),
            "driver": digest(Path("benchmark/reference.py").read_bytes())}


def fingerprints():
    return {f"{engine}/{name}": digest((ROOT / engine / f"{name}.pdf").read_bytes())
            for name in cases() for engine in ENGINES}


def references():
    from reference import generate
    versions = generate(ROOT, FONT, cases())
    dump(ROOT / "reference.json", dict(inputs=inputs(), versions=versions, files=fingerprints()))
    print(versions)


def load(path):
    return json.loads(path.read_text())


def summary(rows):
    ok = [row for row in rows.values() if "error" not in row]
    positions = [row["p95_pt"] for row in ok if row["p95_pt"] is not None]
    result = {"cases": len(rows), "render_rate": len(ok) / len(rows),
              "max_case_p95_pt": max(positions, default=None)}
    for field in ("text_match", "page_match", "breaks_match"):
        result[field + "_rate"] = sum(row[field] for row in ok) / len(rows)
    for field in ("missing", "extra", "compared_chars", "reference_chars"):
        result[field] = sum(row[field] for row in rows.values())
    return result


def current_reference():
    manifest = ROOT / "reference.json"
    if not manifest.exists() or load(manifest)["inputs"] != inputs() or load(manifest)["files"] != fingerprints():
        sys.exit("Missing or changed reference inputs: run compatibility:reference")
    extra = Path("benchmark/tables.py").read_bytes() if CORPUS == "tables" else b""
    if CORPUS == "pagination":
        extra = Path("benchmark/pagination.py").read_bytes() + Path("benchmark/tables.py").read_bytes()
    return digest(manifest.read_bytes() + Path("benchmark/compare.py").read_bytes() +
                  Path("benchmark/render.rb").read_bytes() + extra)


def run(folder, selected):
    from audit import assess, summarize
    from compare import extract, compare
    key = current_reference()
    output = folder / "kumihan"
    output.mkdir(exist_ok=True)
    for name in selected:
        (output / f"{name}.pdf").unlink(missing_ok=True)
    errors = json.loads(subprocess.check_output(
        ["ruby", "benchmark/render.rb", str(FONT), str(output)], input=json.dumps(selected), text=True))
    checks = {}
    engines = {engine: {} for engine in ENGINES}
    for name in selected:
        actual = extract(output / f"{name}.pdf") if name not in errors else (0, [])
        for engine, rows in engines.items():
            ref = extract(ROOT / engine / f"{name}.pdf")
            if not ref[1] and name != "inline-09":
                sys.exit(f"Unextractable reference: {engine}/{name}")
            rows[name] = compare(ref, actual)
            if engine == "chromium":
                if CORPUS == "pagination" and name not in errors:
                    from pagination_audit import assess_fragments
                    checks[name] = assess_fragments(selected[name], ROOT / engine / f"{name}.pdf",
                                                    output / f"{name}.pdf", rows[name])
                else:
                    checks[name] = assess(selected[name], ref, actual)
                if CORPUS == "tables":
                    checks[name]["edge_p95_pt"] = None if name in errors else measure_edges(
                        selected[name], ROOT / engine / f"{name}.pdf", output / f"{name}.pdf")
            if name in errors:
                rows[name]["error"] = errors[name]
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain"]))
    data = dict(key=key, revision=revision, dirty=dirty,
                audit_key=audit_key(),
                audit=checks, audit_summary=summarize(checks),
                versions=load(ROOT / "reference.json")["versions"], engines=engines,
                summary={engine: summary(rows) for engine, rows in engines.items()})
    if not (folder / "initial.json").exists():
        dump(folder / "initial.json", data)
    path = folder / "current.json"
    if path.exists() and load(path)["key"] == key:
        dump(folder / "previous.json", load(path))
    dump(path, data)
    print(json.dumps(data["summary"], indent=2))
    print("Errors:", errors)


def classify(before, after):
    # Prioritize correctness. Mixed signals must be reviewed, not averaged away.
    changes = []
    for key in ("text_match", "page_match", "breaks_match", "compared_chars", "extra", "missing", "p95_pt"):
        old, new = before[key], after[key]
        if old != new and None not in (old, new):
            changes.append(new < old if key in ("missing", "extra", "p95_pt") else new > old)
    if "error" in before or "error" in after:
        changes.append("error" not in after)
    if changes and all(changes):
        return "improved"
    if changes and not any(changes):
        return "regressed"
    return "review"


def diff(folder, data):
    base = os.getenv("BASE", "previous")
    if base not in ("initial", "previous") or not (folder / f"{base}.json").exists():
        sys.exit("No matching baseline; use BASE=initial or run twice")
    old = load(folder / f"{base}.json")
    if old["key"] != data["key"]:
        sys.exit("Reference or comparison code changed")
    for engine, rows in data["engines"].items():
        print(engine)
        counts = dict(improved=0, regressed=0, review=0, unchanged=0)
        for name, row in rows.items():
            before = old["engines"][engine][name]
            changes = {k: (before.get(k), row.get(k)) for k in sorted(before.keys() | row.keys())
                       if before.get(k) != row.get(k)}
            label = classify(before, row) if changes else "unchanged"
            counts[label] += 1
            if changes:
                print(label, name, changes)
        print(counts)
    if old.get("audit_key") and old["audit_key"] == data.get("audit_key"):
        for name, check in data["audit"].items():
            if check != old["audit"][name]:
                print("Structural change:", name, old["audit"][name], "->", check)
    else:
        print("No comparable structural baseline; raw metrics only.")


def verdict(value, target, *, maximum=False, unresolved=False):
    if value is None:
        return "UNMEASURED"
    if (value > target if maximum else value < target):
        return "FAIL"
    return "REVIEW" if unresolved else "PASS"


def category_counts(rows, audits, limit):
    for group in sorted({name.split("-")[0] for name in rows}):
        names = [n for n in rows if n.startswith(group + "-")]
        rendered = [n for n in names if "error" not in rows[n]]
        yield (group, len(names), len(names) - len(rendered),
               sum(not rows[n]["page_match"] for n in rendered),
               sum(not audits[n]["complete"] for n in rendered),
               sum(audits[n]["p95_pt"] is not None and audits[n]["p95_pt"] > limit
                   for n in rendered))


def status(data):
    goals = load(Path("benchmark/goals.json"))
    primary = goals["primary"]
    raw = data["summary"][primary]
    checks = data["audit_summary"]
    print("Primary:", primary, data["versions"][primary])
    if CORPUS in ("expanded", "tables", "pagination"):
        print("Category total errors page_mismatch incomplete_position over_limit")
        for counts in category_counts(data["engines"][primary], data["audit"], goals["max_case_p95_pt"]):
            print(*counts)
    for key in ("render_rate", "page_match_rate"):
        print(key, raw[key], "target", goals[key], verdict(raw[key], goals[key]))
    for key, pending in (("wrap_within_tolerance_rate", "wrap_unresolved"),
                         ("max_case_p95_pt", "position_unresolved")):
        result = verdict(checks[key], goals[key], maximum=key == "max_case_p95_pt",
                         unresolved=bool(checks[pending]))
        print(key, checks[key], "target", goals[key], result)
    print("Position coverage:", checks["compared_chars"], "/", raw["reference_chars"])
    if CORPUS == "pagination":
        edges = [r.get("edge_p95_pt") for r in data["audit"].values()]
        maximum = max((v for v in edges if v is not None), default=None)
        print("Max cell edge p95", maximum, "target 3", verdict(maximum, 3, maximum=True, unresolved=None in edges))
        print("Fragment errors:", {k: v["fragment_error"] for k, v in data["audit"].items() if "fragment_error" in v})
    if CORPUS == "tables":
        print("Raw differences above include safety wraps. Use compatibility:quality for table acceptance.")
        edges = [r["edge_p95_pt"] for r in data["audit"].values()]
        print("Cell edges: unmeasured", edges.count(None), "over 3 pt (diagnostic)",
              sum(v is not None and v > 3 for v in edges),
              "max case p95", max((v for v in edges if v is not None), default=None))
    over = {name: row["p95_pt"] for name, row in data["audit"].items()
            if row["p95_pt"] is not None and row["p95_pt"] > goals["max_case_p95_pt"]}
    print("Over position limit (pt):", over)
    print("Chromium structural checks:", json.dumps(checks, indent=2))
    for key in ("body_omissions", "body_duplicates", "unintended_overlaps", "overflow"):
        print(key, "target", goals[key], "MANUAL REVIEW")
    for engine, values in data["summary"].items():
        print(engine, "raw diagnostics only:", values)
    names = data["engines"][primary]
    reports = sum(n.startswith("reports-") for n in names)
    print("Primitive:", len(names) - reports, "/", goals["primitive_cases"])
    print("Reports:", reports, "/", goals["report_cases"])
    print("External applications: unmeasured /", goals["external_apps"])
    print("Release not certified: manual and unresolved checks cannot pass automatically.")


def main(action):
    ROOT.mkdir(parents=True, exist_ok=True)
    if action == "reference":
        return references()
    name, category = os.getenv("CASE"), os.getenv("CATEGORY")
    selected = {k: v for k, v in cases().items() if (not name or name == k)
                and (not category or k.startswith(category + "-"))}
    if not selected:
        sys.exit("No matching cases")
    folder = ROOT / (name or category) if name or category else ROOT
    folder.mkdir(exist_ok=True)
    if action == "run":
        return run(folder, selected)
    if not (folder / "current.json").exists():
        sys.exit("No results: run compatibility:run first")
    data = load(folder / "current.json")
    if data["key"] != current_reference():
        sys.exit("Stale results: rerun comparison")
    if data.get("audit_key") != audit_key():
        sys.exit("Structural checks changed: rerun comparison")
    if action == "quality":
        if CORPUS not in ("tables", "pagination") or folder != ROOT or data["audit"].keys() != selected.keys():
            sys.exit("Quality requires a full CORPUS=tables or CORPUS=pagination run")
        if any("error" in row for row in data["engines"]["chromium"].values()):
            sys.exit("Table generation failed; rerun after fixing all errors")
        if CORPUS == "pagination":
            from pagination_audit import verify
        else:
            from table_quality import verify
        return verify(selected, ROOT)
    if action == "report":
        from report import report
        return report(folder, ROOT, data)
    if action == "diff":
        return diff(folder, data)
    status(data)


if __name__ == "__main__":
    main(sys.argv[1])
