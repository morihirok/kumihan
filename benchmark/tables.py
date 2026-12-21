"""Synthetic single-table probes. No report data or browser-specific adaptations."""
from collections import defaultdict
from itertools import count
import re

from cases import logo
from compare import p95


def mark_cells(html):
    # The red and blue channels identify probes; green identifies the source cell.
    ids = count(1)

    def mark(match):
        color = f"#dc{next(ids):02x}ee"
        return f'<{match[1]} style="background:{color}"'

    return re.sub(r"<(td|th)\b", mark, html)


def variants(n):
    label = "商品名と数量" * n
    width = 10 * n
    row = f"<tr><td>{label}</td><td>{n}</td><td>1200</td></tr>"
    head = "<tr><th>品名</th><th>数量</th><th>金額</th></tr>"
    span = '<tr><td colspan="2">合計</td><td>1200</td></tr>'
    group = '<tr><th colspan="2">内訳</th><th>単価</th></tr>'
    second = "<tr><td>追加</td><td>300</td></tr>"
    yield "plain", "", row, ""
    yield "percent", f"td:first-child {{width:{width}%}}", row, ""
    yield "partial", f"td:first-child {{width:{width + 75}pt}}", row + span, ""
    yield "colspan", "", span + row, ""
    yield "rowspan", "", f'<tr><td rowspan="2">{label}</td><td>A</td><td>B</td></tr>' + second, ""
    yield "combined", "", f'<tr><td rowspan="2" colspan="2">{label}</td><td>A</td></tr><tr><td>B</td></tr>' + row, ""
    yield "mixed", "", row.replace("<td>", "<th>", 1).replace("</td>", "</th>", 1), ""
    yield "headers", "", f"<thead>{group}{head}</thead><tbody>{row}</tbody>", ""
    yield "columns", "", f'<colgroup><col width="{width}%"/><col span="2"/></colgroup>{row}', ""
    yield "fixed", "table {table-layout:fixed}", row, ""
    yield "auto", "table {table-layout:auto}", row, ""
    yield "collapsed", "table {border-collapse:collapse}", row + row, ""
    yield "edges", "table {border-collapse:collapse}", row + span, ""
    yield "spacing", f"table {{border-collapse:separate;border-spacing:{n}pt {n+1}pt}}", row + row, ""
    yield "empty", f"td {{padding:{n}pt}}", row.replace(label, "") + row, ""
    yield "vertical", f"td {{height:{width+20}pt;vertical-align:middle}}", row, ""
    yield "blocks", "", row.replace(label, f"<p>{label}</p><p>補足</p>"), ""
    yield "image", "", row.replace(label, f'<img src="{logo()}" width="{width}" height="10"/>商品'), ""
    yield "nowrap", "td {white-space:nowrap}", row.replace(label, "ABC-123 " * n), ""
    details = "".join(f"<tr><td>番号{i}</td><td>{i}</td><td>100</td></tr>" for i in range(28 + n * 2))
    yield "pages", "", f"<thead>{head}</thead><tbody>{details}</tbody>", "<tfoot>" + span + "</tfoot>"


def table_cases():
    return {f"{family}-{n}": mark_cells(f"<style>{css}</style><table>{body}{footer}</table>")
            for n in range(1, 6) for family, css, body, footer in variants(n)}


def cell_boxes(path):
    import pymupdf as pdf
    boxes = defaultdict(list)
    with pdf.open(path) as document:
        for page in document:
            for shape in page.get_drawings():
                fill = shape.get("fill")
                if not fill or len(fill) != 3:
                    continue
                red, green, blue = (round(c * 255) for c in fill)
                if (red, blue) == (220, 238):
                    boxes[page.number, green].append(tuple(shape["rect"]))
    return boxes


def compare_edges(reference, actual):
    if not reference or reference.keys() != actual.keys():
        return None
    errors = []
    for key, boxes in reference.items():
        if len(boxes) != 1 or len(actual[key]) != 1:
            return None
        errors.append(max(abs(a - b) for a, b in zip(boxes[0], actual[key][0])))
    return p95(errors)


def measure_edges(html, reference, actual):
    boxes = cell_boxes(reference)
    expected = set(range(1, 1 + len(re.findall(r"<t[hd]\b", html))))
    if {key[1] for key in boxes} != expected:
        return None
    return compare_edges(boxes, cell_boxes(actual))
