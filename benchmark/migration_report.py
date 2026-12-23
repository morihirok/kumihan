"""Side-by-side review sheets for the short migration cases."""
from compare import pdf

ROWS = 6


def sheet(document, paper, language, column):
    page = document.new_page(width=2 * column, height=1003)
    page.draw_rect(pdf.Rect(0, 0, 2 * column, 58), fill=(0.08, 0.17, 0.25), color=None)
    label = "A4" if paper == "a4" else "80 mm"
    for index, engine in enumerate(("Chromium", "Kumihan")):
        page.insert_text((18 + column * index, 34), f"{engine}    /    {label}    /    {language.upper()}",
                         fontsize=16, fontname="hebo", color=(1, 1, 1))
    return page


def insert_case(page, path, x, y, scale):
    with pdf.open(path) as source:
        original = source[0]
        clip = pdf.Rect(0, 0, original.rect.width, 130 / scale)
        bounds = [pdf.Rect(b[:4]) for b in original.get_text("blocks")]
        bounds.extend(shape["rect"] for shape in original.get_drawings())
        if len(source) != 1 or not all(clip.contains(rect) for rect in bounds):
            raise ValueError(f"Review would crop content: {path}")
        target = pdf.Rect(x, y, x + clip.width * scale, y + 130)
        page.show_pdf_page(target, source, 0, clip=clip)


def review(root, results):
    with pdf.open() as doc:
        for index, (name, result) in enumerate(results.items()):
            paper, language, _ = name.split("-")
            scale, column = (1, 626) if paper == "a4" else (1.6, 395)
            if index % ROWS == 0:
                page = sheet(doc, paper, language, column)
            top = 64 + 155 * (index % ROWS)
            page.draw_rect(pdf.Rect(0, top, 2 * column, top + 22), fill=(.92, .95, .97), color=None)
            page.insert_text((18, top + 15), name, fontsize=11, fontname="hebo")
            label = f"p95   Text {result['position']:.2f} pt    /    Edges {result['edge']:.2f} pt"
            page.insert_text((column + 18, top + 15), label, fontsize=11)
            for side, folder in enumerate(("ref", "out")):
                insert_case(page, root / folder / f"{name}.pdf", column * side + 14, top + 23, scale)
        doc.save(root / "review.pdf", garbage=4, deflate=True)
