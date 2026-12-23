"""Verify regions independently of PDF painting order. Every glyph must have an owner."""
from math import dist

from compare import compare, extract, pdf, p95
from table_quality import overlaps


def regions(page, kind):
    shapes = [s["rect"] for s in page.get_drawings() if s["fill"]]
    if kind == "list":
        lines = [r for r in shapes if r.width > 10]
        if len(lines) != 1:
            raise ValueError("expected one underline")
        return lines, [r for r in shapes if r.width <= 10]
    expected = 1 if kind in ("rule", "single") else 2
    if len(shapes) != expected:
        raise ValueError(f"expected {expected} painted regions, found {len(shapes)}")
    shapes.sort(key=lambda r: r.x0)
    if len(shapes) == 2 and shapes[0].intersects(shapes[1]):
        raise ValueError("overlapping columns")
    return shapes, []


def inspect(path, kind, *, candidate=False):
    pages, chars = extract(path)
    if pages != 1:
        raise ValueError("unexpected page count")
    with pdf.open(path) as doc:
        page = doc[0]
        boxes, dots = regions(page, kind)
        if any(not page.rect.contains(r) for r in boxes + dots):
            raise ValueError("paint outside page")
        glyphs = [pdf.Rect(bounds) for span in page.get_texttrace()
                  for cp, _, _, bounds in span["chars"] if not chr(cp).isspace()]
        if not glyphs or not all(page.rect.contains(rect) for rect in glyphs):
            raise ValueError("missing text or text outside page")
        if candidate and overlaps(glyphs):
            raise ValueError("overlapping glyphs")
    groups = [[] for _ in range(len(boxes) + 1)]
    markers = [((r.x0+r.x1)/2, (r.y0+r.y1)/2) for r in dots]
    for char in chars:
        cp, _, x, y = char
        if kind == "list" and cp == "•":
            markers.append((x, y))
            continue
        owner = next((i for i, r in enumerate(boxes) if (x+1, y-2) in r), -1)
        groups[owner].append(char)
    if kind == "list" and len(markers) != 2:
        raise ValueError("missing or extra list markers")
    return groups, boxes, markers


def audit(name, reference, output):
    kind = name.split("-")[-1]
    before, boxes, markers = inspect(reference, kind)
    after, drawn, points = inspect(output, kind, candidate=True)
    distances = []
    for a, b in zip(before, after, strict=True):
        result = compare((1, a), (1, b))
        if not result["text_match"] or not result["breaks_match"]:
            raise ValueError("region text or line breaks differ")
        distances.extend(dist(x[2:], y[2:]) for x, y in zip(a, b, strict=True))
    edges = [abs(x - y) for a, b in zip(boxes, drawn, strict=True) for x, y in zip(a, b)]
    if any(dist(a, b) > 5 for a, b in zip(markers, points, strict=True)):
        raise ValueError("marker position")
    if kind not in ("rule", "list"):
        if not before[-2] or not after[-2] or max(edges[-4:]) > 3:
            raise ValueError("right column")
        if dist(before[-2][0][2:], after[-2][0][2:]) > 5:
            raise ValueError("right text position")
    return dict(identified_chars=len(distances), markers=len(points), position=p95(distances), edge=p95(edges),
                passed=p95(distances) <= 5 and p95(edges) <= 3)
