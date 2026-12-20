"""Phase 9: deterministic interaction and boundary probes, not a holdout set."""
from itertools import product

from cases import logo, table


def expanded_cases():
    result = {}

    def matrix(group, variants, settings, render):
        for i, (variant, setting) in enumerate(product(variants, settings), 1):
            result[f"{group}-{i:02}"] = render(variant, setting)

    widths = [70, 96, 121, 180, 245]
    matrix("wrap", ["（納品日）翌日、発送。", "AB-103/XYZ 123,456 円", "東京 Osaka 大阪", "品番ABC0123456789"],
           widths, lambda text, w: f'<p style="width:{w}pt;line-height:16pt">{text * 3}</p>')
    matrix("cascade", ["font-size:14pt", "text-align:right", "line-height:1.6", "letter-spacing:1px"],
           ["p", ".note", "div p", "p.note", "#notice"],
           lambda prop, selector: f'<style>p {{font-size:10pt}} {selector} {{{prop}}}</style>'
           '<div style="width:120pt"><p id="notice" class="note">受付番号 12345<br>発行日 4月</p></div>')
    matrix("nested", ["margin:0 auto", "padding:2mm", "border:1px solid", "margin-left:10%"],
           widths, lambda style, w: f'<div style="width:{w}pt;{style}">'
           '<div style="padding:3pt;border:1pt solid"><p style="text-align:right">金額 1200</p></div></div>')
    matrix("mixed", ["strong", "small", "span", "b"], [8, 12, 16, 20, 28],
           lambda tag, size: f'<p style="width:145pt">金額 <{tag} style="font-size:{size}pt">12,345</{tag}> 円（税込）<br>備考</p>')
    matrix("media", ["text-align:center", "text-align:right", "padding:4pt", "margin:5pt auto"],
           widths, lambda style, w: f'<p style="{style}"><img src="{logo()}" width="{w}"></p><p>発行元</p>')
    matrix("cells", ["padding:2pt 6pt", "height:32pt", "vertical-align:bottom", "border-bottom:3px double"],
           [135, 185, 230, 300, 410],
           lambda style, w: table(3, style=f"width:{w}pt", cell=style, label="部品セット（青）"))
    matrix("boundary", ["padding:1pt", "height:16pt", "font-size:15pt", "border:0"],
           [28, 30, 32, 34, 65], lambda style, n: table(n, cell=style) + '<p>以上</p>')
    matrix("paging", ["page-break-before:always", "page-break-inside:avoid", "padding:6pt", "border:1px solid"],
           [39, 40, 41, 42, 43], lambda style, n: '<p style="line-height:18pt">' +
           '<br>'.join(f"記録 {i}" for i in range(n)) + f'</p><div style="{style}"><p>確認欄</p><p>署名</p></div>')
    for n in (1, 8, 29, 80):
        result[f"reports-billing-{n}"] = (
            f'<h1>請求明細書</h1><p>株式会社サンプル 御中</p>{table(n)}'
            f'<p style="text-align:right">合計 {60*n*(n+1):,} 円</p>')
        result[f"reports-shipping-{n}"] = (
            f'<p><img src="{logo()}" width="90"></p><h2>出荷票</h2>' +
            table(n, label="交換部品（標準）", cell="padding:3pt") + '<p>受領印</p>')
        result[f"reports-ledger-{n}"] = (
            '<h2>入出庫台帳</h2><table><thead><tr><th>番号</th><th>入庫</th><th>出庫</th></tr></thead><tbody>' +
            ''.join(f'<tr><td>{i}</td><td>{2*i}</td><td>{i%5}</td></tr>' for i in range(1, n+1)) +
            '</tbody></table>')
        result[f"reports-log-{n}"] = '<h1>作業日報</h1>' + ''.join(
            f'<div style="page-break-inside:avoid"><h2>作業 {i}</h2><p>検査完了。次回は再確認。</p></div>'
            for i in range(1, n+1))
        result[f"reports-summary-{n}"] = (
            '<h2>月次集計</h2>' + table(n, cell="text-align:right") +
            '<div style="page-break-inside:avoid;padding:4pt"><p>承認欄</p><p>担当者</p></div>')
    return result
