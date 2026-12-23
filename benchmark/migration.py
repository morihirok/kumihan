"""Trusted synthetic browser-mode reports. Reference and candidate use identical markup."""
from pathlib import Path
import hashlib
import json
import shutil
import subprocess
import sys

from compare import compare, extract
from migration_audit import audit
from migration_report import review

ROOT = Path("tmp/phase15")
FONT = Path("tmp/ZenKakuGothicNew-Regular.ttf")
CSS = """
@font-face {font-family: Print; src: url(font.ttf)}
body {margin:0; font-family:Print; font-size:12pt; line-height:18pt}
p, h1, ul {margin:0}
h1 {font-size:14pt; font-weight:normal}
.line {border-bottom:2px solid #000;margin:10px 0}
.group {overflow:hidden}
.left {background:#ccddff}
.right {background:#ffddcc}
"""


def fragments(japanese):
    title, item, end, label = (("明細", "国産の新鮮な野菜の詰合せ", "合計", "お届け先") if japanese
                               else ("Report", "Fresh fruit and vegetables ", "Total", "Customer 01"))
    right = '<span class="right" style="float:right">1,200</span>'
    return {
        "rule": f'<p>{title}</p><div class="line"></div>',
        "list": f'<p>{title}<br><ul><li><u>{label}</u></li><li>{item.strip()}</li></ul></p>',
        "single": f'<div class="group">{right}</div>',
        "wrap": f'<div class="group"><span class="left" style="float:left;max-width:200px">{(item*2).strip()}</span>{right}</div>',
        "auto": f'<div class="group"><div class="left" style="display:inline-block"><p>{label}</p></div>'
                '<div class="right" style="float:right;width:110px"><p>ABC</p></div></div>',
        "date": f'<div style="position:relative"><h1 class="left" style="display:inline-block">{title}</h1>'
                '<p class="right" style="position:absolute;right:0;display:inline-block">2026-12-01</p></div>',
    }, end


def cases(content=fragments):
    for paper, mm, margin in [('a4', 210, 12.7), ('roll', 80, 2)]:
        for language in ['ja', 'en']:
            blocks, end = content(language == 'ja')
            for kind, body in blocks.items():
                html = f'<!DOCTYPE html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body>{body}<p>{end}</p></body></html>'
                yield f'{paper}-{language}-{kind}', dict(html=html, mm=mm, margin=margin)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def reference(root=ROOT, content=fragments):
    from playwright.sync_api import sync_playwright
    directory = root/'ref'
    directory.mkdir(parents=True, exist_ok=True)
    if (directory/'locked.json').exists():
        raise ValueError('Archive the old reference first')
    shutil.copyfile(FONT, directory/'font.ttf')
    with sync_playwright() as api:
        browser = api.chromium.launch(channel='chrome', args=['--allow-file-access-from-files'])
        page = browser.new_page()
        page.emulate_media(media='print')
        for name, case in cases(content):
            source = directory/f'{name}.html'
            source.write_text(case['html'])
            page.goto(source.resolve().as_uri())
            page.evaluate('document.fonts.ready')
            assert page.evaluate("document.fonts.check('12pt Print')")
            page.pdf(path=directory/f'{name}.pdf', width=f"{case['mm']}mm", height='297mm', print_background=True,
                     margin=dict.fromkeys(['left','right','top','bottom'], f"{case['margin']}mm"))
        (directory/'locked.json').write_text(json.dumps(dict(version=browser.version,
            hashes={p.name:digest(p) for p in directory.iterdir()}),indent=2))
        browser.close()


def checked_cases(directory, content=fragments):
    corpus = dict(cases(content))
    manifest = json.loads((directory / "locked.json").read_text())
    files = {"font.ttf"} | {f"{name}.{ext}" for name in corpus for ext in ("html", "pdf")}
    if files != set(manifest["hashes"]) or len(corpus) < 24:
        raise ValueError("Incomplete reference inventory")
    for filename, sha in manifest["hashes"].items():
        if digest(directory / filename) != sha:
            raise ValueError(f"Reference changed: {filename}")
    if digest(FONT) != digest(directory / "font.ttf"):
        raise ValueError("Font differs from reference")
    for name, case in corpus.items():
        if case["html"] != (directory / f"{name}.html").read_text():
            raise ValueError(f"Input changed: {name}")
    return corpus


def run(root=ROOT, content=fragments, check=audit, report=review):
    directory = root / "ref"
    corpus = checked_cases(directory, content)
    out = root / "out"
    out.mkdir(exist_ok=True)
    command = ["bundle", "exec", "ruby", "benchmark/migration.rb", str(FONT), str(out)]
    errors = json.loads(subprocess.check_output(command, text=True, input=json.dumps(corpus)))
    results = {}
    for name in corpus:
        if name in errors:
            results[name] = dict(error=errors[name])
            continue
        ref, candidate = directory / f"{name}.pdf", out / f"{name}.pdf"
        # Retain paint-order diagnostics separately from the per-region comparison.
        row = results[name] = dict(raw=compare(extract(ref), extract(candidate)), sha256=digest(candidate))
        try:
            row.update(check(name, ref, candidate))
        except ValueError as exc:
            row.update(error=str(exc))
    (root / "status.json").write_text(json.dumps(results, indent=2))
    for key, result in results.items():
        print(key, result.get("error") or (result["position"], result["edge"], result["passed"]))
    if not all(row.get("passed") for row in results.values()):
        raise SystemExit("Migration quality checks failed")
    report(root, results)
    print(f"{len(results)} numerical passes. Review the rendered pages before signing off.")


if __name__ == "__main__":
    {"reference": reference, "run": run}[sys.argv[1]]()
