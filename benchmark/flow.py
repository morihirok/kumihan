"""Regression cases for browser-mode vertical flow and decoration."""
from pathlib import Path
import sys

from migration import reference, run

ROOT = Path("tmp/phase16")


def fragments(japanese):
    label, end = ("明細", "合計") if japanese else ("Item", "Total")
    title = f"<p>{label}</p>"
    line = '<div style="margin:30px 0"><hr style="margin:10px 0"></div>'
    empty = '<div style="margin:30px 0"></div>'
    return {
        "row": f'<table style="width:100%;border-collapse:collapse"><tr style="background-color:#ccc"><td>{label}</td></tr><tr><td>123</td></tr></table>',
        "link": f'<p>1 <a href="/">{label}</a> 2</p>',
        "inline": f'<div class="group"><div style="float:left;width:120px"><p style="display:inline-block;border-bottom:2px solid #000">{label}</p></div><div style="float:right">123</div></div>',
        "parent": title + line,
        "empty": title + empty,
        "combined": (title * 9 + line + title + empty) * 3,
    }, end


if __name__ == "__main__":
    if sys.argv[1:] == ["reference"]:
        reference(ROOT, fragments)
    elif sys.argv[1:] == ["run"]:
        from flow_audit import audit, review
        run(ROOT, fragments, audit, review)
    else:
        sys.exit("expected reference or run")
