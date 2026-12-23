# Report compatibility lab

Development only. Chrome (Chromium engine), Docker, Python 3.12 with venv,
and a local static Zen Kaku Gothic New Regular TTF are required in addition
to the Ruby bundle. No browser or Python packages ship in the gem.
Only run trusted synthetic fixtures: the browser has local file access.
Do not put external app data, fonts or generated files in this directory.

```sh
export FONT="$PWD/tmp/ZenKakuGothicNew-Regular.ttf"
PYTHON=python3.12 bundle exec rake compatibility:setup
tmp/compat-env/bin/python -B benchmark/test_compare.py
bundle exec rake compatibility:reference
bundle exec rake compatibility:run
bundle exec rake compatibility:status
bundle exec rake compatibility:report
# After changing the engine:
bundle exec rake compatibility:run
bundle exec rake compatibility:diff
bundle exec rake compatibility:diff BASE=initial
```

Open `tmp/compatibility/index.html`. Repeat report after each run to refresh
the gallery. Use `CASE=box-04` or `CATEGORY=table` with run, status, report
or diff for isolated results. Do not run concurrent jobs in one checkout.
The previous full result rotates on each full run. The first run is retained as initial.json.
Archive it before starting a new reference series. Mixed changes require review. Regenerating references invalidates comparisons;
keep the same machine, browser, font and Docker image for a series.

The 50 primitive and 10 report cases are synthetic, not a population estimate.
Compare engines separately. The reference wrapper sets A4, 12.7 mm margins,
12 pt text, zero block margins and explicit fixed table styling. Both browsers
use the same font file; Qt loads it as a system font for text extraction.
The Debian wkhtmltopdf build may shrink content differently from patched Qt.
The Ruby driver mirrors the supported heading sizes, margin reset, table width, cell padding
and border rules. Changing that driver starts a new comparison series; archive
initial.json before running a new series. Version, case, font and PDF fingerprints are recorded under tmp.

- Rates count cases, including failures. Missing/extra are differences in
  non-whitespace character counts, including repeated headers. They flag
  candidates, not confirmed lost or duplicated body content.
- Break match requires identical extracted character order and the same
  page transitions and baseline changes (>2 pt). Columns and mixed font
  sizes can affect extraction. Compare character origins only for identical
  sequences and same-page pairs. See compared_chars for coverage. The
  summary reports the worst per-case nearest-rank p95 distance, not a pooled percentile.
- The report shows grayscale pages and absolute pixel differences at 72 dpi
  within the common page area. Darker pixels indicate differences. Check
  missing pages, clipping, overlaps and image-only cases manually.
- goals.json defines the Chromium targets: 100% generation, at least 98%
  page-count agreement and 98% wrapping within tolerance. Every text case
  must have a p95 displacement of at most 5 pt. Missing or duplicated body
  content, unintended overlaps and overflow must all be zero. These require
  manual review. Unknown results never certify a pass. Qt is diagnostic only.
- For verified tables, compare repeated headers separately from body text.
  Measure distances only on the same page. Partial p95 values can reveal a
  failure but cannot establish a pass. Raw sequence metrics remain diagnostic.
  External apps are evaluated separately and never included in this corpus.

### Structural review

Chromium print is primary. wkhtmltopdf measures migration differences only.
Keep strict extraction and geometry metrics alongside the structural checks;
never interpret missing coordinate comparisons as zero error.

The structural audit covers synthetic, single-table fixtures with an explicit
thead and tbody. It checks the complete ordered sequence of non-whitespace text
against source rows and requires a repeated header and at least one detail row
on each table page. Signed row offsets are cumulative counts at **each** page
boundary (Kumihan minus Chromium). Aim for zero; tolerate at most one row per
boundary with equal page counts. Unsupported structures or inconsistent rows
require review, not an automatic pass.

For text cases, compare the number and offsets of inferred line endings after
removing only verified repeated headers. For tables, verify source text order
and compare each cell independently: a change of baseline between columns
is not a wrap. Non-cell text before and after the table is checked separately.
The raw whole-page break diagnostic is unchanged. Automatic breaks may move by one
non-whitespace character. Explicit br positions must match exactly. The metric
uses extraction order and baseline changes, not OCR or a semantic analysis of
cells. Check mixed sizes, punctuation, numeric splits, blank pages, images,
overlap, clipping and forced/avoided page breaks visually before acceptance.

Run both metric test files with:
```sh
tmp/compat-env/bin/python -B -m unittest discover -s benchmark
```

## Expanded comparison (Phase 9)

The default 60-case core suite retains its original files and scores. The
expanded suite adds 180 distinct inputs under `tmp/compatibility/phase9/`.
It uses the same drivers, font and thresholds, but has independent references,
history and gallery. Do not average the two suites' percentages.

```sh
# Once, in the prepared lab, for a new expanded reference series only:
CORPUS=expanded bundle exec rake compatibility:reference
# Repeat after changes:
CORPUS=expanded bundle exec rake compatibility:run
CORPUS=expanded bundle exec rake compatibility:status
CORPUS=expanded bundle exec rake compatibility:report
CORPUS=expanded BASE=initial bundle exec rake compatibility:diff
```

Eight 4-by-5 matrices probe wrapping, cascade, nested boxes, mixed typography,
images, cells, table boundaries and pagination. Five report families vary
from 1 to 80 records. These are development probes, not independent holdouts
or a promise of support. Use `CATEGORY=boundary` or `CASE=reports-ledger-80`
with the expanded run and inspection commands to isolate a case or family.

In the category breakdown, errors are counted separately. Other columns
cover rendered outputs only and may overlap: e.g. a partial match can already
exceed the position limit. Overall rates still include failures. Review
repeated headers and extraction order before diagnosing missing body text.

## Table comparison (Phase 11)

Use `CORPUS=tables` for a separate 100-case series in
`tmp/compatibility/phase11/`. Run the following from the repository root:

```sh
# Only for the first reference generation in a prepared lab:
CORPUS=tables bundle exec rake compatibility:reference
CORPUS=tables bundle exec rake compatibility:run
CORPUS=tables bundle exec rake compatibility:status
CORPUS=tables bundle exec rake compatibility:report
CORPUS=tables BASE=initial bundle exec rake compatibility:diff
CORPUS=tables bundle exec rake compatibility:quality
```

Twenty families vary text, dimensions or record counts across five inputs.
They include unsupported markup deliberately. The existing report-mode driver
and fixed browser reset remain in use; explicit table-layout rules override
the browser reset. This suite is not a browser-mode or application benchmark.
The `partial` family applies width to both a single cell and a spanning cell.
Keep failures in the denominator; never combine this series with core or expanded.

For Chromium only, each source cell has a distinct background color. Match
painted rectangles by page and color, including repeated headers. For each
matched cell take the largest absolute difference of its four edges, then
the nearest-rank p95 per case. This measures painted fills, not stroke
centers or DOM dimensions. Missing, duplicate or mismatched rectangles
leave the case unmeasured and fail the quality check.

Run `quality` on the full inventory after `run`. It checks text and image
ownership, repeated headers and footers, page membership, overlapping glyph
boxes, overflow and internal rules. The standard limits are 5 pt per-case
text p95, 3 pt edge p95 and at most one character of wrap drift.
The raw status retains two known Chromium collisions: `nowrap-4` and
`nowrap-5`. For these alone, require a two-line wrap within the first cell,
allow the displaced text and one line of extra height, and still check
unaffected text, other edges and all safety conditions. They count in the
100-case denominator but not as matching Chromium wraps. Do not extend
this exception to new inputs without reviewing the original PDFs.

Inspect the gallery for clipping, misplaced content, extra internal rules,
overlaps, images and split rows. Neither a matching fill nor an unchanged
error certifies correct rendering. Keep the existing text and pagination
gates and review requirements.

## Pagination (Phase 12)

Use `CORPUS=pagination` with the same reference, run, status, diff and report
tasks in an isolated `tmp/compatibility/phase12/` series. The 100 inputs cover
20 families of five sizes, including row groups spanning multiple pages,
explicit row breaks, images, long text and repeating sections. Each cell
retains its own background marker across pages. Keep the full series
separate from the 100 table probes, core and expanded.

After a full run, use `CORPUS=pagination bundle exec rake compatibility:quality`.
The check reads both sets of PDFs and matches each painted cell fragment by
source ID and page. It reconstructs body text across pages, verifies repeated
headers and footers separately, and checks image counts, ownership and size.
Reference glyphs are attributed by center or baseline (conflicts fail).
Output glyphs and images must fit entirely within their cell, without overlap.
Prefix paragraphs precede the first cell on page one.

The current inventory requires exact text, page membership and line breaks
for an automatic pass, plus a maximum per-case p95 of 5 pt for character
positions and 3 pt for painted edges. Any ambiguity requires review; do not
infer success from the aggregate page count. Inspect rendered page boundaries
for background, rules, image clipping and repeated sections.

### Browser migration checks

Run from the project root with the same development environment as above.
The static font is read from `tmp/ZenKakuGothicNew-Regular.ttf`.

```sh
# Once: create trusted synthetic references, then keep them unchanged.
tmp/compat-env/bin/python -B benchmark/migration.py reference
# After each change:
tmp/compat-env/bin/python -B benchmark/migration.py run
```

This separate 24-case matrix crosses A4 and 80 mm paper with Japanese
and Latin text, six layouts each. The height is 297 mm for both papers.
The runner checks the embedded markup and the reference HTML, font and
PDF hashes. Archive the directory first if starting a new comparison series.
A failed run exits nonzero. Review the current `tmp/phase15/status.json`
before opening `tmp/phase15/review.pdf`; a previous sheet is not evidence
for a failed run.

Raw PDF paint order can differ for floats and absolute elements. The gate
compares each colored column and the remaining flow separately, requiring
identical text and breaks inside each. List markers may be paths or glyphs;
check both their count and position separately. Require one page, complete
coverage, no overlapping glyphs or out-of-page content, text p95 at most
5 pt and painted edge p95 at most 3 pt per case. Check right-hand text
and box positions separately. Visually inspect the four review sheets:
they omit blank lower page areas, not report content. Do not count a
numerical pass alone as visual approval.

### Browser flow checks

Use the same environment and font for 24 additional A4 and 80 mm cases:

```sh
# Once, before changing the renderer:
tmp/compat-env/bin/python -B benchmark/flow.py reference
# For each candidate:
tmp/compat-env/bin/python -B benchmark/flow.py run
```

Inspect `tmp/phase16/status.json` and all pages of `tmp/phase16/review.pdf`
after a successful run. The left page is Chrome and the right page is
Kumihan. Check row backgrounds, link decoration, inline-block borders,
parent and empty-block spacing, and a repeated sequence near the page
bottom. Each case requires one page, matching text and line breaks, no
glyph overlap in the candidate, text p95 and final baseline error at most
5 pt, and measured edges within 3 pt. The float comparison reads both
columns in visual order; raw paint order is retained in the JSON.
