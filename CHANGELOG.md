## [Unreleased]

### Changed

- Collapse adjoining absolute vertical margins across normal-flow containers
  and empty blocks in browser mode to avoid unnecessary page breaks.
- Use content widths for inline-block paragraphs in floated or inline-block
  columns and include images when measuring auto-sized side columns in
  browser mode. Standalone inline-block divs are supported as well.
- Apply row backgrounds to cells without an explicit background. In browser
  mode, links with an href default to blue underlined text.

- Browser mode now starts the first page at the top margin. If the previous
  720 pt cap applied, pass `y: 720` or `--y 720` to retain that origin.

- Repeat `tfoot` on every table page. Use `tfoot { display: table-row-group }`
  to keep the previous non-repeating behavior.

- Treat partial CSS cell widths on sized tables as content widths when space
  permits. Set `box-sizing: border-box` for the previous outer width.

- Place an absolute right child below its sibling when top is omitted,
  except after an inline-block sibling in browser mode.
  Add `top: 0` to retain the previous top-right alignment.

- Reserve padding, borders and margins within the available width for auto-sized root paragraphs.
- Snap CSS borders to whole pixels after zoom, with a one-pixel minimum
  for positive widths. This may change wrapping and page breaks. Direct
  Ruby drawing retains point widths.

- Replace the automatic HTML block gap with overridable paragraph and heading
  margins. Adjacent sibling margins collapse to the larger value. Headings
  scale relative to the parent font; headings and header cells default to bold.
  Existing templates may reflow. See the README for reset styles.

- Center HTML header cells by default while respecting inherited and explicit alignment.

### Added

- Add opt-in `fit_to_width: true` and `--fit-to-width` for oversized HTML reports.
- Support flat lists inside paragraphs, wrapped underlines, and empty div borders.
- In browser mode, fit auto-sized side columns beside right floats, respect
  label maximum widths, and place a standalone right float inside a div.

- Support child-position selectors, literal `:root` variables and styled
  page counters. Browser mode recognizes caller-supplied font families and
  `@font-face` aliases without loading font URLs.
- Support one nested table per cell, mixed heading and text metrics,
  browser percentage column sizing, adjacent left columns and empty
  page-break markers.

- Honor forced page breaks between table body rows, including inside row spans.

- Split oversized row groups across pages without duplicating merged cell
  content. Reserve non-repeating headers on the first fragment only.

- Support explicit `box-sizing` on table cells, including shared border widths.

- Honor `white-space: nowrap` on cells with the same safety wrapping as inline spans.

- Distribute spanning cell widths across unspecified columns.

- Lay out inline PNG and JPEG images alongside text in table cells.

- Share collapsed borders across unequal column and row spans.

- Support column widths via `colgroup` and `col`, including `span`, and
  explicit `table-layout: fixed` and `auto`.

- Support `rowspan` with optional `colspan` and keep connected rows together
  across page breaks.

- Mix `th` and `td` cells within a row and repeat multi-row table headers
  as a unit across page breaks.

- Accept a single `div` around table rows while preserving row order,
  header detection and CSS ancestry.

- Opt into browser-style HTML defaults with `html_defaults: :browser` or
  `--html-defaults browser`. Use font metrics for automatic line spacing,
  center table cells vertically, and share flexible column widths by content.
  Unused stylesheet rules no longer trigger unsupported declaration errors
  in this mode. The default remains `:report`.

- Support explicit `@page` margins and bottom page counters, skip screen-only
  media blocks, and render horizontal rules and inline labels.

- Support collapsed table borders, separate border spacing, `:first-child`,
  text transforms, numeric font weights, RGB colors, and `em` padding and
  border widths.

- Select static CID-keyed CFF1 collection faces with `font_indices:` and
  `subset: false`. Support Unicode format 12 character maps.

- Add a development-only comparison suite for synthetic reports with
  per-page visual comparisons against Chromium and wkhtmltopdf.

- Support border-box sizing for text blocks and divs.

- Align pairs of report items with opposing floats or a right-anchored label.

- Lay out inline-block text, span offsets and images alongside text in paragraphs.

- Support letter-spacing, word-break: break-all and overflow-wrap: anywhere for report text.

- Use CSS height as a minimum content height for table cells.

- Keep blocks and tables together with page-break-inside: avoid when they fit on a fresh page.

- Limit image dimensions with CSS max-width and max-height, including percentage widths.

- Lay out nested divs with content widths, automatic horizontal margins and per-page box decorations.

- Repeat a leading all-header row even when the table omits thead.

- Preserve loose text in divs, separate nested paragraphs, and render flat bulleted lists.

- Render bold and italic aliases, link text, and common currency and symbol references.

- Supply a stylesheet separately from HTML with `css:` or `--css PATH`.

- Scale HTML content before wrapping and pagination with `zoom:` or `--zoom`.

- Accept physical units for paper dimensions, page margins, and CSS lengths.

- Support CSS percentage widths and font sizes, unitless line heights,
  multi-value spacing, horizontal auto margins, and paragraph and table row borders.

- Support CSS selector lists, IDs, compound selectors, descendant and child
  combinators, specificity, and `!important`.

- Allow unsupported CSS declarations to be skipped with warnings or silently
  via `unsupported_css:` and `--unsupported-css`. Strict mode remains the default.

- Subset embedded TrueType fonts by default while preserving glyph IDs.
  Use `subset: false` or `--no-subset` to embed full fonts.

- Embed PNG and JPEG logos from Base64 data URIs, a Ruby image map, a custom
  resolver, or a local asset directory (`asset_root:` / `--asset-root`).
- Support text color, font weight, synthetic bold, cell vertical alignment,
  cell paragraphs, h3 through h6, and annotated XHTML documents.
- Add an opt-in missing-glyph policy that uses the font’s .notdef glyph.

- Generate Japanese report PDFs from HTML with `Kumihan.render` or the
  `kumihan --html` CLI, using a supplied TrueType font.
- Support configurable page dimensions and vertical margins, automatic
  pagination, repeating table headers, and table footers.
- Support report tables with fixed or percentage column widths, colspan,
  cell alignment, per-side padding and borders, and cell backgrounds.
- Support embedded CSS with simple selectors, pixel lengths, paragraph
  backgrounds and vertical margins, and inline `white-space: nowrap`.
- Accept optional bold and italic TrueType fonts for `strong` and `em`,
  and render `small` at a reduced size.

### Fixed

- Respect middle and bottom alignment when a cell sets its own minimum height.

- Compress embedded TrueType programs with Flate.
- Keep ASCII words together when possible, wrap oversized nowrap spans,
  and paginate table rows too tall for a fresh page.

- Reject HTML content placed outside the page and table text that cannot fit
  without splitting an unbreakable run.
- Use the same default HTML placement in the Ruby API and CLI, and report
  CLI output write errors without a stack trace.

## [0.1.0] - 2026-04-24

- Initial release
