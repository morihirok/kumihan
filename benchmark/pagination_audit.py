"""Verify fragments against the marked, trusted Phase 12 HTML and Chromium PDFs."""
from collections import defaultdict
import re

import pymupdf as pdf

from audit import compact
from compare import compare, extract
from table_quality import check_rules, overlaps, owner
from tables import cell_boxes, compare_edges


def verify_source(html, contents, pages):
    # Reconstruct each source cell, not the page stream: long cells resume
    # after their neighbors and the next page's repeated sections.
    markup = re.sub(r"<style>.*?</style>", "", html, flags=re.S)
    prefix = compact(markup.split("<table>")[0])
    if contents.get((0, 0), "") != prefix:
        raise ValueError("wrong content before table")
    cells = list(re.finditer(r"<t[dh]\b[^>]*>(.*?)</t[dh]>", markup, re.S))
    if {key for _, key in contents if key} != set(range(1, len(cells) + 1)):
        raise ValueError("missing or unexpected cell")
    for key, cell in enumerate(cells, 1):
        expected = compact(cell[1])
        sections = re.findall(r"<(thead|tbody|tfoot)>", markup[:cell.start()])
        section = sections[-1] if sections else "tbody"
        repeated = section != "tbody" and not re.search(section + r"[^{}]*\{[^}]*table-row-group", html)
        parts = [contents[p, key] for p in range(pages) if (p, key) in contents]
        if (parts != [expected] * pages if repeated else "".join(parts) != expected):
            raise ValueError(f"incorrect content in cell {key}")


def verify_images(ref, out):
    if ref.keys() != out.keys():
        raise ValueError("image page or owner changed")
    for key, images in ref.items():
        for a, b in zip(images, out[key], strict=True):
            if max(abs(x - y) for x, y in zip(a, b)) > 5:
                raise ValueError("image moved")
            if any(abs((a[i+2] - a[i]) - (b[i+2] - b[i])) > 0.75 for i in (0, 1)):
                raise ValueError("image size changed")


def reference_owner(cells, rect, origin):
    # Chromium can paint a baseline below the background of a fragmented
    # rowspan. Use the glyph center for attribution only, never for output safety.
    center = (rect.tl + rect.br) / 2
    # Some embedded fonts report invalid vertical extents. A conflicting
    # baseline and center must never be assigned to different owners.
    matches = [key for key, box in cells.items() if box.contains(center) or box.contains(pdf.Point(origin))]
    if len(matches) != 1:
        raise ValueError("ambiguous reference glyph")
    return matches[0]


def read_page(page, cells, actual):
    if not cells or not page.get_text().strip():
        raise ValueError("blank page")
    if actual:
        if overlaps(cells.values()) or any(not page.rect.contains(box) for box in cells.values()):
            raise ValueError("overlapping or out-of-page cells")
        check_rules(page, cells)
    top = min(box.y0 for box in cells.values())
    text = {key: "" for key in cells}
    runs = []
    # Bounds from texttrace are em boxes, not the larger font ascent/descent.
    for span in page.get_texttrace():
        if span["type"] == 1:
            continue
        for codepoint, _, origin, bbox in span["chars"]:
            rect = pdf.Rect(bbox)
            runs.append(rect)
            if chr(codepoint).isspace():
                continue
            if page.number == 0 and origin[1] < top:
                key = 0
            else:
                key = owner(cells, rect) if actual else reference_owner(cells, rect, origin)
            text[key] = text.get(key, "") + chr(codepoint)
    pictures = defaultdict(list)
    for image in page.get_image_info():
        rect = pdf.Rect(image["bbox"])
        pictures[page.number, owner(cells, rect)].append(image["bbox"])
        runs.append(rect)
    if actual and (overlaps(runs) or any(not page.rect.contains(r) for r in runs)):
        raise ValueError("overlapping or out-of-page content")
    return {(page.number, k): v for k, v in text.items()}, pictures


def inspect(path, boxes, actual):
    pages = defaultdict(dict)
    for (number, key), (box,) in boxes.items():
        pages[number][key] = pdf.Rect(box)
    contents, pictures = {}, {}
    with pdf.open(path) as document:
        for page in document:
            texts, images = read_page(page, pages[page.number], actual)
            contents.update(texts)
            pictures.update(images)
    return contents, pictures


def check(html, reference, actual, raw):
    expected, boxes = cell_boxes(reference), cell_boxes(actual)
    edge = compare_edges(expected, boxes)
    if edge is None:
        raise ValueError("ambiguous or missing fragment on a page")
    ref_text, ref_images = inspect(reference, expected, False)
    out_text, out_images = inspect(actual, boxes, True)
    verify_source(html, ref_text, raw["reference_pages"])
    verify_source(html, out_text, raw["pages"])
    if ref_text != out_text:
        raise ValueError("text changed page or cell")
    verify_images(ref_images, out_images)
    if sum(map(len, out_images.values())) != html.count("<img"):
        raise ValueError("wrong number of images")
    if not raw["text_match"] or not raw["page_match"] or raw["compared_chars"] != raw["reference_chars"]:
        raise ValueError("incomplete text or page coverage")
    return edge


def assess_fragments(html, reference, actual, raw):
    result = dict(complete=False, text_expected=True, table=True, images="<img" in html,
                  compared_chars=0, p95_pt=None, wrap_delta=None, row_deltas=None,
                  explicit_match=None, edge_p95_pt=None)
    try:
        result["edge_p95_pt"] = check(html, reference, actual, raw)
    except (ValueError, OSError, RuntimeError) as exc:
        result["fragment_error"] = str(exc)
        return result
    # Identical cell IDs, content and page numbers prove exact row boundaries.
    # Only claim zero line drift when every non-space break index matches.
    result.update(complete=True, compared_chars=raw["compared_chars"], p95_pt=raw["p95_pt"],
                  explicit_match=raw["breaks_match"], wrap_delta=0 if raw["breaks_match"] else None,
                  row_deltas=[0] * (raw["pages"] - 1))
    return result


def verify(cases, root):
    if len(cases) != 100:
        raise SystemExit("Expected 100 pagination probes")
    errors, results = {}, []
    for name, html in cases.items():
        paths = [root / engine / f"{name}.pdf" for engine in ("chromium", "kumihan")]
        try:
            raw = compare(*map(extract, paths))
            edge = check(html, *paths, raw)
            if raw["p95_pt"] is None or raw["p95_pt"] > 5 or edge > 3 or not raw["breaks_match"]:
                raise ValueError("text, edges or line boundaries outside tolerance")
            results.append((raw["pages"], raw["compared_chars"], raw["p95_pt"], edge))
        except (ValueError, OSError, RuntimeError) as exc:
            errors[name] = str(exc)
    if errors:
        raise SystemExit(f"Pagination failures: {errors}")
    pages, chars, positions, edges = zip(*results)
    print(f"PASS: {len(results)} tables, {sum(pages)} pages, {sum(chars)} characters, "
          f"max p95 text {max(positions)}pt, edges {max(edges)}pt")
