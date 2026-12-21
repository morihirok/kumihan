"""Structural checks for the trusted synthetic corpus, alongside the raw PDF diff."""
from html import unescape
from itertools import groupby
import re

from math import dist

from compare import breaks, p95


def compact(markup):
    return "".join(unescape(re.sub(r"<[^>]+>", "", markup)).split())


def text(chars):
    return "".join(c[0] for c in chars)


def footer_text(html):
    footer = re.search(r"</tbody>\s*<tfoot>(.*?)</tfoot>", html, re.S)
    return compact(footer[1]) if footer else ""


def table_boundaries(html, document):
    """Count complete source rows before each break in a single repeated-header table."""
    match = re.fullmatch(r"(.*?)<thead>(.*?)</thead><tbody>(.*?)</tbody>(.*)", html, re.S)
    if not match or html.count("<table") != 1:
        return None
    prefix, head, body, suffix = match.groups()
    header = compact(head)
    footer = footer_text(html)
    rows = [compact(row) for row in re.findall(r"<tr[^>]*>(.*?)</tr>", body, re.S)]
    if not rows or not header or not all(rows):
        return None
    count, chars = document
    pages = [text(group) for _, group in groupby(chars, key=lambda c: c[1])]
    if len(pages) != count or not pages or not pages[0].startswith(compact(prefix)):
        return None
    pages[0] = pages[0][len(compact(prefix)):]
    boundaries = []
    index = 0
    for number, page in enumerate(pages):
        if not page.startswith(header):
            return None
        page = page[len(header):]
        start = index
        while index < len(rows) and page.startswith(rows[index]):
            page = page[len(rows[index]):]
            index += 1
        if index == start:
            return None
        if index == len(rows):
            # Everything after the final row is body, even across page breaks.
            trailing = page + "".join(pages[number + 1:])
            return boundaries if trailing == compact(suffix) else None
        if page != footer:
            return None
        boundaries.append(index)
    return None


def wrap_delta(html, ref, out):
    # Trusted synthetic HTML only. Verify source order before using cell offsets.
    if "<table" in html:
        if compact(html) != text(ref):
            return None
        parts = re.split(r"</?t[dh]\b[^>]*>", html)
        lengths = [len(compact(part)) for part in parts]
    else:
        lengths = [len(ref)]
    offset = delta = 0
    for length in lengths:
        end = offset + length
        expected = breaks(ref[offset:end])
        observed = breaks(out[offset:end])
        if len(expected) != len(observed):
            return None
        delta = max(delta, max((abs(x - y) for x, y in zip(expected, observed)), default=0))
        offset = end
    return delta if offset == len(ref) else None


def assess(html, reference, actual):
    html = re.sub(r"<style>.*?</style>", "", html, flags=re.S)
    ref, out = reference[1], actual[1]
    repeated = ([], [])
    result = {"complete": False, "compared_chars": 0, "p95_pt": None,
              "wrap_delta": None, "explicit_match": None, "row_deltas": None,
              "table": "<thead>" in html, "text_expected": bool(ref), "images": "<img" in html}
    if result["table"]:
        a, b = table_boundaries(html, reference), table_boundaries(html, actual)
        if a is None or b is None or len(a) != len(b):
            return result
        result["row_deltas"] = [y - x for x, y in zip(a, b)]
        # Keep the first header and final footer in source order. Measure every copy.
        header = compact(html.split("<thead>")[1].split("</thead>")[0])
        footer = footer_text(html)
        ref, ref_copies = split_copies(ref, len(header), len(footer), len(a))
        out, out_copies = split_copies(out, len(header), len(footer), len(b))
        repeated = (ref_copies, out_copies)
    if not ref or text(ref) != text(out):
        return result
    pairs = zip(ref + repeated[0], out + repeated[1])
    distances = [dist(a[2:], b[2:]) for a, b in pairs if a[1] == b[1]]
    result.update(p95_pt=p95(distances), compared_chars=len(distances),
                  complete=len(distances) == len(reference[1]) and reference[0] == actual[0])
    expected, observed = breaks(ref), breaks(out)
    explicit = [len(compact(html[:m.start()])) - 1 for m in re.finditer(r"<br\s*/?>", html)]
    result["explicit_match"] = all(i in expected and i in observed for i in explicit)
    result["wrap_delta"] = wrap_delta(html, ref, out)
    return result


def split_copies(chars, header, footer, repeats):
    body, copies = [], []
    for page, group in groupby(chars, key=lambda c: c[1]):
        line = list(group)
        start = header if 0 < page <= repeats else 0
        end = len(line) - footer if page < repeats else len(line)
        copies.extend(line[:start])
        copies.extend(line[end:])
        body.extend(line[start:end])
    return body, copies


def summarize(results):
    # Include failed and unresolved text cases in the denominator.
    texts = [r for r in results.values() if r["text_expected"]]
    wraps = [r for r in texts if r["explicit_match"] and r["wrap_delta"] is not None and r["wrap_delta"] <= 1]
    tables = {k: r["row_deltas"] for k, r in results.items() if r["table"]}
    return {
        "text_cases": len(texts),
        "compared_chars": sum(r["compared_chars"] for r in texts),
        "max_case_p95_pt": max((r["p95_pt"] for r in texts if r["p95_pt"] is not None), default=None),
        "position_unresolved": [k for k, r in results.items() if r["text_expected"] and not r["complete"]],
        "wrap_within_tolerance_rate": len(wraps) / len(texts) if texts else None,
        "wrap_unresolved": [k for k, r in results.items() if r["text_expected"] and r["wrap_delta"] is None],
        "explicit_mismatch": [k for k, r in results.items() if r["explicit_match"] is False],
        "row_offsets": {k: v for k, v in tables.items() if v},
        "row_failures": [k for k, v in tables.items() if v and max(map(abs, v)) > 1],
        "row_unresolved": [k for k, v in tables.items() if v is None],
        "review_images": [k for k, r in results.items() if r["images"]],
    }
