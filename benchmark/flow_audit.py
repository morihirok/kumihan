"""Inspect all pages, including the final line and visible decorations."""
from math import dist

from compare import compare, extract, p95, pdf
from table_quality import overlaps


def decoration(path, kind, *, candidate=False):
    with pdf.open(path) as doc:
        if len(doc) != 1:
            raise ValueError("unexpected page break")
        page = doc[0]
        glyphs = [pdf.Rect(bounds) for span in page.get_texttrace()
                  for cp, _, _, bounds in span["chars"] if not chr(cp).isspace()]
        if not glyphs or not all(page.rect.contains(rect) for rect in glyphs):
            raise ValueError("missing text or glyph outside page")
        # Chrome kerning can overlap advance boxes (e.g. "To").
        if candidate and overlaps(glyphs):
            raise ValueError("overlapping glyphs")
        shapes = sorted((s for s in page.get_drawings() if s["fill"] and s["rect"].width > 3),
                        key=lambda s: s["rect"].y0)
        if kind == "link":
            colors = [s["color"] for b in page.get_text("dict")["blocks"]
                      for line in b["lines"] for s in line["spans"]]
            if colors != [0, 0x0000ee, 0, 0]:
                raise ValueError(f"unexpected link colors {colors}")
        for shape in shapes:
            if not page.rect.contains(shape["rect"]):
                raise ValueError("decoration outside page")
        return shapes


def audit(name, reference, output):
    kind = name.split("-")[-1]
    a, b = extract(reference), extract(output)
    if kind == "inline":
        # The two floats can paint in opposite orders on the same baseline.
        for _, chars in (a, b):
            chars.sort(key=lambda c: (c[1], c[3], c[2]))
    result = compare(a, b)
    if not result["text_match"] or not result["breaks_match"]:
        raise ValueError("text or line breaks differ")
    before, after = decoration(reference, kind), decoration(output, kind, candidate=True)
    # Chrome paints the top and bottom borders of the default horizontal rule.
    if kind in ("parent", "combined"):
        before = before[::2]
    expected = {"combined": 3, "empty": 0}.get(kind, 1)
    if len(before) != expected or len(after) != expected:
        raise ValueError("missing or extra decoration")
    if kind in ("row", "link") and dist(before[0]["fill"], after[0]["fill"]) > .01:
        raise ValueError("wrong fill color")
    edges = [abs(i-j) for s, t in zip(before, after) for i, j in zip(s["rect"], t["rect"])]
    positions = [dist(x[2:], y[2:]) for x, y in zip(a[1], b[1], strict=True)]
    last = abs(a[1][-1][3] - b[1][-1][3])
    return dict(position=p95(positions), edge=p95(edges) or 0, last=last,
                passed=p95(positions) <= 5 and last <= 5 and max(edges, default=0) <= 3)


def review(root, results):
    with pdf.open() as report:
        for name in results:
            for column, folder in enumerate(("ref", "out")):
                with pdf.open(root / folder / f"{name}.pdf") as source:
                    width, height = source[0].rect.br
                    if not column:
                        page = report.new_page(width=width*2, height=height+24)
                    page.insert_text((width*column+8, 16), f"{name} / {folder}")
                    page.show_pdf_page(pdf.Rect(width*column, 24, width*(column+1), height+24), source, 0)
        report.save(root / "review.pdf")
