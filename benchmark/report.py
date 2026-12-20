from html import escape
from itertools import zip_longest
import json

from compare import raster, difference


def previews(folder, root, engine, name, failed):
    ref = raster(root / engine / f"{name}.pdf")
    out = [] if failed else raster(folder / "kumihan" / f"{name}.pdf")
    for index, (a, b) in enumerate(zip_longest(ref, out), 1):
        yield f"<h3>Page {index}</h3><section>"
        for label, image in [(engine, a), ("Kumihan", b), ("Difference", difference(a, b) if a and b else None)]:
            if not image:
                yield "<div>Page missing</div>"
                continue
            filename = f"{engine}-{name}-{index}-{label}.png"
            image.save(str(folder / "images" / filename))
            yield f'<div>{label}<a href="images/{filename}"><img loading="lazy" src="images/{filename}"></a></div>'
        yield "</section>"


def report(folder, root, results):
    (folder / "images").mkdir(exist_ok=True)
    with (folder / "index.html").open("w") as html:
        html.write("""<!doctype html><meta charset="utf-8"><title>Kumihan comparison</title>
<style>body{font:16px sans-serif;background:#edf1f4;color:#123;margin:3%}
section{display:grid;grid-template-columns:repeat(3,1fr);gap:15px} img{width:100%;display:block}
details{background:white;margin:6px;padding:12px}summary{cursor:pointer}pre{white-space:pre-wrap}</style>
<h1>Kumihan / report comparison</h1>""")
        html.write(escape(str(results["versions"])))
        checks = results.get("audit_summary", "NOT MEASURED")
        html.write(f'<h2>Chromium structural checks</h2><pre>{escape(json.dumps(checks, indent=2))}</pre>')
        for engine, rows in results["engines"].items():
            html.write(f'<h2>{engine}</h2><pre>{escape(json.dumps(results["summary"][engine], indent=2))}</pre>')
            for name, row in rows.items():
                audit = results["audit"][name] if engine == "chromium" else {}
                value = audit.get("p95_pt", row.get("p95_pt"))
                label = "not measured" if value is None else f"{value} pt"
                if audit and not audit["complete"]:
                    label += " (review)"
                html.write(f'<details><summary>{name} | {escape(row.get("error", label))}</summary>')
                if audit:
                    html.write(f"<pre>{escape(json.dumps(audit, indent=2))}</pre>Raw metrics:")
                html.write(f"<pre>{escape(json.dumps(row, indent=2))}</pre>")
                html.writelines(previews(folder, root, engine, name, "error" in row))
                html.write("</details>")
    print((folder / "index.html").resolve())
