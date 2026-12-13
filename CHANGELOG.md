## [Unreleased]

### Added

- Generate Japanese report PDFs from HTML with `Kumihan.render` or the
  `kumihan --html` CLI, using a supplied TrueType font.
- Support configurable page dimensions and vertical margins, automatic
  pagination, repeating table headers, and non-repeating table footers.
- Support report tables with fixed or percentage column widths, colspan,
  cell alignment, per-side padding and borders, and cell backgrounds.
- Support embedded CSS with simple selectors, pixel lengths, paragraph
  backgrounds and vertical margins, and inline `white-space: nowrap`.
- Accept optional bold and italic TrueType fonts for `strong` and `em`,
  and render `small` at a reduced size.

### Fixed

- Reject HTML content placed outside the page and table text that cannot fit
  without splitting an unbreakable run.
- Use the same default HTML placement in the Ruby API and CLI, and report
  CLI output write errors without a stack trace.

## [0.1.0] - 2026-04-24

- Initial release
