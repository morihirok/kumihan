"""Page, character and raster diagnostics; no OCR or fuzzy matching."""
from collections import Counter
from math import ceil, dist
import pymupdf as pdf


def extract(path):
    chars = []
    with pdf.open(path) as document:
        for page in document:
            for block in page.get_text("rawdict", flags=pdf.TEXTFLAGS_RAWDICT & ~pdf.TEXT_PRESERVE_IMAGES)["blocks"]:
                for line in block.get("lines", []):
                    for span in line["spans"]:
                        for glyph in span["chars"]:
                            if not glyph["c"].isspace():
                                chars.append((glyph["c"], page.number, *glyph["origin"]))
        return len(document), chars


def p95(values):
    return round(sorted(values)[ceil(len(values) * 0.95) - 1], 3) if values else None


def breaks(chars):
    return [i for i, (a, b) in enumerate(zip(chars, chars[1:]))
            if a[1] != b[1] or abs(a[3] - b[3]) > 2]


def compare(reference, actual):
    pages, ref = reference
    count, out = actual
    expected = "".join(c[0] for c in ref)
    observed = "".join(c[0] for c in out)
    missing = Counter(expected) - Counter(observed)
    extra = Counter(observed) - Counter(expected)
    same = expected == observed
    distances = [dist(a[2:], b[2:]) for a, b in zip(ref, out) if a[1] == b[1]] if same else []
    return dict(pages=count, reference_pages=pages, page_match=pages == count,
                missing=sum(missing.values()), extra=sum(extra.values()), text_match=same,
                breaks_match=same and breaks(ref) == breaks(out),
                p95_pt=p95(distances), compared_chars=len(distances), reference_chars=len(ref))


def raster(path):
    with pdf.open(path) as document:
        for page in document:
            yield page.get_pixmap(matrix=pdf.Matrix(1, 1), colorspace=pdf.csGRAY)


def difference(left, right):
    width, height = min(left.width, right.width), min(left.height, right.height)
    a, b = left.samples, right.samples
    # Compare physical coordinates, never resize one engine's output to fit another.
    pixels = b"".join(bytes(255 - abs(x - y) for x, y in zip(
        a[i * left.width:i * left.width + width], b[i * right.width:i * right.width + width]))
        for i in range(height))
    return pdf.Pixmap(pdf.csGRAY, width, height, pixels, False)
