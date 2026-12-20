"""Synthetic report fragments only. No application templates or captured data."""
from base64 import b64encode
import struct
import zlib


def logo():
    def chunk(name, data):
        return (struct.pack(">I", len(data)) + name + data +
                struct.pack(">I", zlib.crc32(name + data)))
    header = struct.pack(">IIBBBBB", 2, 1, 8, 2, 0, 0, 0)
    pixels = bytes([0, 40, 90, 180, 60, 180, 200])
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b"")
    return "data:image/png;base64," + b64encode(data).decode()


def table(count, style="", cell="", label="商品"):
    rows = "".join(f'<tr><td style="{cell}">{label} {i}</td><td>{i * 120}</td></tr>'
                   for i in range(1, count + 1))
    return (f'<table style="{style}"><thead><tr><th>項目</th><th>合計</th></tr></thead>'
            f'<tbody>{rows}</tbody></table>')


def cases():
    groups = {
        "box": [
            f'<p style="{style}">金額 1200</p>' for style in (
                "padding: 6pt", "margin: 4pt 8pt", "border: 2pt solid #456",
                "padding: 6pt; text-align: right", "width: 60%; margin: 0 auto",
                "border-top: 2pt solid", "width: 100%; box-sizing: border-box; padding: 8pt",
                "width: 40%; background: #eee", "padding-left: 12pt", "margin-bottom: 10pt")
        ],
        "text": [
            f'<p style="width: 140pt; {style}">請求書 ABC123 商品名と数量を確認する。</p>'
            for style in ("font-size: 10pt", "font-size: 150%", "line-height: 1.6",
                          "text-align: right", "text-align: center", "letter-spacing: 1pt",
                          "font-weight: bold", "color: #346", "word-break: break-all",
                          "overflow-wrap: anywhere")
        ],
        "table": [
            table(3, style="width: 80%"), table(4, style="width: 200pt"),
            table(3, cell="padding: 8pt"), table(2, cell="height: 30pt"),
            table(2, cell="background: #eee"), table(2, cell="text-align: right"),
            table(2, cell="border: 0"), table(3, cell="font-size: 18pt"),
            table(2, label="長い商品名" * 6),
            '<table><tr><td>品名</td><td>金額</td></tr><tr><td colspan="2">備考</td></tr></table>'
        ],
        "inline": [
            '<p>合計 <strong>120</strong> 円</p>', '<p>税額 <small>内税</small></p>',
            '<p>商品<br>数量</p>', '<p>金額 &yen;120</p>',
            '<p><span style="white-space: nowrap">ABC 123</span></p>',
            '<p>数量<span style="margin-left: 8pt">10</span></p>',
            '<div><span style="float: left">合計</span><span style="float: right">120</span></div>',
            '<div style="width: 80pt; padding: 5pt"><p>商品</p></div>',
            f'<p><img src="{logo()}" width="80"></p>',
            f'<p>ロゴ<img src="{logo()}" width="30"><br>発行日</p>'
        ],
        "flow": [
            '<p>一</p><p>二</p>', '<p>一</p><p style="page-break-before: always">二</p>',
            '<div style="padding: 6pt; border: 1pt solid"><p>宛先</p><p>会社</p></div>',
            '<div style="width: 80%; margin: 0 auto"><p style="text-align: right">合計</p></div>',
            '<p style="margin-bottom: 10pt">一</p><p style="margin-top: 6pt">二</p>',
            '<p style="line-height: 18pt">' + "<br>".join(f"明細{i}" for i in range(55)) + "</p>",
            table(40), table(60, cell="padding: 8pt"), table(32) + '<div style="page-break-inside: avoid"><p>合計</p><p>120</p></div>',
            '<div style="position: relative"><h1>見積</h1><p style="position: absolute; right: 0">2026</p></div>'
        ]
    }
    result = {f"{group}-{i:02}": html for group, entries in groups.items()
              for i, html in enumerate(entries, 1)}
    result.update({
        "reports-invoice": "<h1>請求書</h1><p>発行日 2026/01/02</p>" + table(5) + '<p style="text-align: right">合計 1800</p>',
        "reports-delivery": "<h2>納品書</h2><p>配送先<br>東京都</p>" + table(38),
        "reports-estimate": '<h1 style="text-align: center">見積書</h1>' + table(3, label="品目と仕様" * 8),
        "reports-receipt": '<div style="width: 180pt; margin: 0 auto"><h2>領収書</h2>' + table(4) + "<p>内税 120</p></div>",
        "reports-order": f'<p><img src="{logo()}" width="120"></p><h2>注文書</h2>' + table(2),
        "reports-statement": "<h2>取引明細</h2>" + table(75) + "<p>以上</p>",
        "reports-contract": "<h1>契約書</h1>" + "".join(f"<p>第{i}条　" + "契約の内容を確認します。" * 8 + "</p>" for i in range(12)),
        "reports-summary": '<div style="border: 1pt solid; padding: 8pt"><h2>月次集計</h2>' + table(6) + "</div>",
        "reports-tax": "<h2>税率別集計</h2>" + table(2, label="課税対象") + '<div style="page-break-inside: avoid"><p>小計 360</p><p>消費税 36</p></div>',
        "reports-bilingual": '<h2>Report 月報</h2><p>Product ID: ABC-123</p>' + table(4, label="Item 商品")
    })
    return result
