"""Trusted synthetic pagination probes. Every source cell has a stable marker."""
from cases import logo
from tables import mark_cells

HEAD = "<tr><th>分類</th><th>項目</th><th>金額</th></tr>"
FOOT = '<tr><td colspan="2">合計</td><td>1200</td></tr>'


def report(body, css="", head=HEAD, foot="", prefix=""):
    header = f"<thead>{head}</thead>" if head else ""
    footer = f"<tfoot>{foot}</tfoot>" if foot else ""
    return mark_cells(f"<style>{css}</style>{prefix}<table>{header}<tbody>{body}</tbody>{footer}</table>")


def details(count, span=1, label="商品", start=0):
    merged = f'<td rowspan="{count}" colspan="{span}">{label}</td>'
    rows = []
    for i in range(count):
        first = (merged if i == 0 else "") if span else f"<td>{label}</td>"
        middle = f"<td>明細{start + i}</td>" if span != 2 else ""
        rows.append(f"<tr>{first}{middle}<td>{100 + start + i}</td></tr>")
    return "".join(rows)


def variants(n):
    count = 31 + 7 * n
    rows = details(count)
    plain = details(count, span=0)
    prefix = "<p>表題</p>" * (2 * n)
    yield "ordinary", report(plain, head="")
    yield "joined", report(rows)
    yield "combined", report(details(count, span=2))
    yield "centered", report(rows, "td {vertical-align:middle}")
    yield "bottom", report(rows, "td {vertical-align:bottom}")
    yield "offset", report(rows, prefix=prefix)
    yield "rules", report(rows, "table {border-collapse:collapse}")
    yield "gaps", report(rows, "table {border-spacing:2pt}")
    yield "summary", report(rows, foot=FOOT)
    yield "headings", report(rows, head='<tr><th colspan="3">一覧</th></tr>' + HEAD, foot=FOOT)
    yield "once", report(rows, "thead, tfoot {display:table-row-group}", foot=FOOT)
    yield "groups", report(details(14, start=0) + details(count, start=14))
    yield "avoid", report(plain, "tr {page-break-inside:avoid}", prefix=prefix)
    for side in ("before", "after"):
        marked = plain.replace(f"<tr><td>商品</td><td>明細{n * 4}</td>",
                               f'<tr class="cut"><td>商品</td><td>明細{n * 4}</td>')
        yield side, report(marked, f".cut {{page-break-{side}:always}}")
    lines = [f"説明{i}" for i in range(48 + n * 12)]
    text = "<br/>".join(lines)
    image = f'<img src="{logo()}" width="64" height="32"/>'
    pictured = "<br/>".join(lines[:49] + [image] + lines[49:])
    yield "tall", report(f"<tr><td>番号</td><td>{text}</td><td>100</td></tr>")
    yield "picture", report(f"<tr><td>図</td><td>{pictured}</td><td>100</td></tr>")
    yield "longspan", report(details(count, label=text))
    yield "photo", report(details(count, label=image + "商品"))
    yield "wrapped", report(details(count, label="明細欄の説明文です。" * (72 + 6 * n)))


def pagination_cases():
    return {f"{family}-{n}": html for n in range(1, 6) for family, html in variants(n)}
