"""Final Chromium checks for the trusted, color-marked table inventory."""
from collections import Counter, defaultdict
from math import dist
import re

import pymupdf as pdf

from audit import assess, compact
from compare import extract
from tables import cell_boxes, compare_edges

SAFETY_WRAPS = {"nowrap-4", "nowrap-5"}


def overlaps(rectangles):
    # The PDF writer rounds to hundredths of a point.
    active = []
    for box in sorted(rectangles, key=lambda r: r.y0):
        active = [r for r in active if r.y1 - box.y0 > 0.02]
        for other in active:
            if (min(other.x1, box.x1) - max(other.x0, box.x0) > 0.02 and
                    min(other.y1, box.y1) - box.y0 > 0.02):
                return True
        active.append(box)
    return False


def owner(cells, rect):
    matches = [key for key, box in cells.items()
               if box.x0 - 0.02 <= rect.x0 and box.y0 - 0.02 <= rect.y0
               and box.x1 + 0.02 >= rect.x1 and box.y1 + 0.02 >= rect.y1]
    if len(matches) != 1:
        raise ValueError("content outside a unique cell")
    return matches[0]


def check_rules(page, cells):
    for shape in page.get_drawings():
        rect = shape["rect"]
        if shape["type"] == "s":
            if not any(all(abs(x - y) < 1 for x, y in zip(box, rect)) for box in cells.values()):
                raise ValueError("stroke not on a cell perimeter")
        elif shape["fill"] == (0., 0., 0.):
            if any(rect.intersects(box + (1, 1, -1, -1)) for box in cells.values()):
                raise ValueError("rule inside a cell")


def check_page(page, cells, source):
    if not cells or overlaps(cells.values()) or any(not page.rect.contains(c) for c in cells.values()):
        raise ValueError("empty page, overlapping cells or page overflow")
    texts, images, runs = defaultdict(str), Counter(), []
    for span in page.get_texttrace():
        if span["type"] == 1:  # synthetic bold stroke, not another text fill
            continue
        for codepoint, _, _, bounds in span["chars"]:
            rect = pdf.Rect(bounds)
            texts[owner(cells, rect)] += chr(codepoint)
            runs.append(rect)
    for image in page.get_image_info():
        rect = pdf.Rect(image["bbox"])
        images[owner(cells, rect)] += 1
        runs.append(rect)
    for key in cells:
        if "".join(texts[key].split()) != compact(source[key]):
            raise ValueError(f"wrong text in cell {key}")
        if images[key] != source[key].count("<img"):
            raise ValueError(f"wrong image count in cell {key}")
    if overlaps(runs):
        raise ValueError("overlapping content")
    check_rules(page, cells)


def check_safety(reference, actual, boxes, expected):
    # Only the overflowing suffix of the first cell may move to the next line.
    ref, out = reference[1], actual[1]
    left, _, right, _ = boxes[0, 1][0]
    first = [c for c in out if left <= c[2] < right]
    if len({round(c[3], 1) for c in first}) != 2:
        raise ValueError("expected a two-line safety wrap")
    for a, b in zip(ref, out, strict=True):
        if b[2] < right and b[3] > first[0][3] + 2:
            continue
        if dist(a[2:], b[2:]) > 5:
            raise ValueError("unrelated text moved")
    for key, (box,) in boxes.items():
        original = expected[key][0]
        if max(abs(x - y) for x, y in zip(box[:3], original[:3])) > 3:
            raise ValueError("unrelated edge moved")
        if not 0 < box[3] - original[3] <= 17.4:
            raise ValueError("expected at most one extra 14.4pt line plus tolerance")


def check_case(name, html, root):
    paths = [root / engine / f"{name}.pdf" for engine in ("chromium", "kumihan")]
    reference, actual = map(extract, paths)
    result = assess(html, reference, actual)
    if not result["complete"] or not result["explicit_match"] or any(result["row_deltas"] or []):
        raise ValueError("incomplete text, explicit break or row boundary mismatch")
    source = dict(enumerate(re.findall(r"<t[hd]\b[^>]*>(.*?)</t[hd]>", html, re.S), 1))
    expected, boxes = map(cell_boxes, paths)
    edge = compare_edges(expected, boxes)
    if edge is None or {key for _, key in boxes} != source.keys():
        raise ValueError("missing, ambiguous or misplaced cell")
    with pdf.open(paths[1]) as document:
        for page in document:
            cells = {key: pdf.Rect(rect) for (p, key), (rect,) in boxes.items() if p == page.number}
            check_page(page, cells, source)
    if name in SAFETY_WRAPS:
        check_safety(reference, actual, boxes, expected)
    elif result["wrap_delta"] is None or result["wrap_delta"] > 1 or result["p95_pt"] > 5 or edge > 3:
        raise ValueError("wrap, position or edge outside tolerance")
    return result["p95_pt"], edge, result["compared_chars"]


def verify(cases, root):
    if len(cases) != 100 or not SAFETY_WRAPS.issubset(cases):
        raise SystemExit("Unexpected table inventory")
    results, failures = {}, {}
    for name, html in cases.items():
        try:
            results[name] = check_case(name, html, root)
        except (ValueError, OSError, RuntimeError) as exc:
            failures[name] = str(exc)
    if failures:
        raise SystemExit(f"Table checks failed: {failures}")
    standard = [v for k, v in results.items() if k not in SAFETY_WRAPS]
    print(f"PASS: {len(results)} tables, {sum(v[2] for v in results.values())} non-space characters")
    print(f"Standard: {len(standard)}, max p95 text {max(v[0] for v in standard)}pt, edges {max(v[1] for v in standard)}pt")
    print("Safety wraps (raw text p95, edge p95, characters):", {k: results[k] for k in sorted(SAFETY_WRAPS)})
