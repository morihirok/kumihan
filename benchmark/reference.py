import shutil
import subprocess
from playwright.sync_api import sync_playwright

IMAGE = "kumihan-wkhtml:bookworm"
RESET = """
@font-face { font-family: Report; src: url(font.ttf); }
body { margin: 0; font: 12pt/1.2 Report; }
p,h1,h2 { margin: 0 }
h1 { font-size: 24pt } h2 { font-size: 18pt }
table { width: 100%; table-layout: fixed; border-spacing: 0 }
td,th { padding: 4pt; vertical-align: top; border: 1pt solid black; }
"""


def generate(root, font, cases):
    work = root / "wkhtmltopdf"
    chrome = root / "chromium"
    for directory in (work, chrome):
        directory.mkdir(exist_ok=True)
    shutil.copyfile(font, work / "font.ttf")
    with sync_playwright() as api:
        browser = api.chromium.launch(channel="chrome", args=["--allow-file-access-from-files"])
        page = browser.new_page()
        page.emulate_media(media="print")
        for name, fragment in cases.items():
            html = work / f"{name}.html"
            html.write_text(f'<!DOCTYPE html><meta charset="utf-8"><style>{RESET}</style>{fragment}')
            page.goto(html.resolve().as_uri())
            page.evaluate("document.fonts.ready")
            if not page.evaluate("document.fonts.check('12pt Report')"):
                raise RuntimeError("Reference font failed to load")
            page.pdf(path=chrome / f"{name}.pdf", format="A4", print_background=True,
                     margin=dict.fromkeys(["top", "bottom", "left", "right"], "12.7mm"))
        version = browser.version
        browser.close()
    docker = ["docker", "run", "--rm", "--network", "none", "-v",
              f"{work.resolve()}:/work", "-v",
              f"{(work / 'font.ttf').resolve()}:/usr/local/share/fonts/report.ttf:ro",
              "--entrypoint", "sh", IMAGE, "-ec"]
    command = """wkhtmltopdf --version
family=$(fc-scan --format "%{family[0]}" font.ttf)
for f in "$@"; do
  sed "/@font-face/d;s/1.2 Report/1.2 '$family'/" "$f.html" > input.html
  wkhtmltopdf -q --enable-local-file-access -T 12.7mm -B 12.7mm -L 12.7mm -R 12.7mm input.html "$f.pdf"
done"""
    wk = subprocess.check_output(docker + [command, "sh", *cases], text=True)
    return {"chromium": version, "wkhtmltopdf": wk.strip()}
