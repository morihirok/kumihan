# Kumihan

Generate Japanese PDF invoices, delivery notes, and receipts from HTML and CSS
in pure Ruby. Kumihan wraps text, splits tables across pages, and repeats
table headers without launching a browser.

Kumihan is a report layout engine, not a browser. If you're migrating from
wkhtmltopdf, check [HTML and CSS support](#html-and-css-support) first.

[Quick start](#quick-start) · [CLI](#cli) · [Rails and Sinatra](#rails-and-sinatra) · [Rendering options](#rendering-options) · [Pagination](#pagination)

## Quick start

**Requirements:** Ruby 4.0 or later and a supported static font covering the
characters in your report. For Japanese, try Zen Kaku Gothic New Regular.

Add Kumihan to your Gemfile and run `bundle install`:

```ruby
gem "kumihan", git: "https://github.com/morihirok/kumihan.git"
```

Replace the font path below with your local file. `Kumihan.render` returns
PDF bytes, which you can write to disk or send in an HTTP response.

```ruby
require "kumihan"

html = "<h1>請求書</h1><p>No. 123</p>"
pdf = Kumihan.render(html, font_path: "/path/to/font.ttf")
File.binwrite("invoice.pdf", pdf)
```

## CLI

To try the CLI without a font file, generate a plain ASCII PDF:

```sh
bundle exec kumihan hello.pdf --text "Hello Kumihan"
```

For HTML, pass the output path first, then the HTML file and font:

```sh
bundle exec kumihan invoice.pdf --html invoice.html --font /path/to/font.ttf
```

From a checkout, try the [multi-page invoice](examples/invoice.html) with
a full Japanese font. Look for wrapped descriptions, repeated column
headings, right-aligned amounts, and totals on the last page.

```sh
ruby -Ilib exe/kumihan invoice.pdf \
  --html examples/invoice.html \
  --font /path/to/ZenKakuGothicNew-Regular.ttf
```

Run `bundle exec kumihan --help` for all options.

## Rails and Sinatra

Render ERB in your application. Pass the resulting HTML to Kumihan and let
your framework handle the HTTP response.

### Rails controller

```ruby
html = render_to_string(template: "invoices/show", formats: [:html], layout: false)
pdf = Kumihan.render(html, font_path: Rails.root.join("fonts", "report.ttf"))
send_data pdf, filename: "invoice.pdf", type: "application/pdf", disposition: "inline"
```

### Sinatra route

```ruby
get "/invoice.pdf" do
  content_type "application/pdf"
  html = erb(:invoice, layout: false)
  Kumihan.render(html, font_path: "/path/to/font.ttf")
end
```

## Rendering options

Numbers are in points (pt). Paper dimensions and top/bottom page margins
also accept lengths in pt, px, mm, cm, or in. For an 80 × 190 mm receipt,
use `page_width: "80mm", page_height: "190mm"` or
`--page-width 80mm --page-height 190mm`. PDF coordinates start at the bottom left.

| Ruby keyword | CLI flag | Purpose |
| --- | --- | --- |
| `font_path:` | `--font` | Regular font, required for HTML |
| `bold_font_path:` | `--bold-font` | Optional font for `strong` |
| `italic_font_path:` | `--italic-font` | Optional font for `em` |
| `page_width:`, `page_height:` | `--page-width`, `--page-height` | Paper size (default: A4 portrait) |
| `page_margin_top:`, `page_margin_bottom:` | `--page-margin-top`, `--page-margin-bottom` | Pagination margins (default: 72 pt each) |
| `x:`, `y:` | `--x`, `--y` | First block position, within the page |
| `width:` | `--width` | Layout width (default: 450 pt or the space to the right edge, whichever is smaller) |
| `size:` | `--size` | Base font size (default: 12 pt) |
| `zoom:` | `--zoom` | Positive HTML content scale (default: 1) |
| `fit_to_width:` | `--fit-to-width` | Retry an oversized HTML layout at a smaller scale (default: off) |
| `html_defaults:` | `--html-defaults` | `:report` (default) or `:browser` |

Use `html_defaults: :browser` when the template relies on browser defaults.
It gives fragments an implicit `body`, applies an 8px body margin inside
the layout area, and uses the regular font's vertical metrics for automatic
paragraph, heading and table cell line spacing. Explicit CSS margins and
line heights take precedence. This does not select fonts or enable a browser
engine. See the stylesheet migration notes for how unused rules are handled.

With `:browser` and an explicit `@page`, empty fixed `div` elements may
anchor to `top: 0` or `bottom: 0` with an absolute vertical margin.
Like Chromium, a negative bottom margin can extend the printable area
and produce pages containing only generated footers. The extension is
limited to 100 page heights. Fixed content is not supported.

Without `@page`, the layout starts at x = 72 pt by default. Browser mode
starts at the top margin on every page, before body and block margins.
Report mode starts the first page at y = 720 pt or the top margin,
whichever is lower. An explicit `y:` overrides the first page's starting
height. PDF coordinates increase upwards from the bottom edge.

`zoom: 1.28` scales text, absolute CSS lengths, and images to 128% before
wrapping and pagination. Paper size, page margins, the starting position,
and the available layout width stay fixed. Percentages use their normal
reference size. A fixed-width box can therefore exceed the page after zooming.
When migrating from wkhtmltopdf, start at `zoom: 1.0` rather than copying
`--zoom`: the old renderer may also have shrunk the page to fit. Match the
paper, margins and fonts first. Compare the width of a fixed-size box and
the position of the first line, then check wrapping and totals on later pages.

### Fitting a fixed-width template

If a fixed-width box is wider than the layout area, Kumihan normally raises
`Kumihan::Error`. To try a smaller scale instead:

```ruby
pdf = Kumihan.render(
  html, font_path: font_path, html_defaults: :browser,
  page_margin_top: "10mm", page_margin_bottom: "10mm",
  fit_to_width: true
)
```

```sh
bundle exec kumihan report.pdf --html report.html --font font.ttf \
  --html-defaults browser --page-margin-top 10mm --page-margin-bottom 10mm --fit-to-width
```

Kumihan retries the whole document, not just the offending box. It keeps
the paper, page margins and layout area fixed. The scale never exceeds
the requested `zoom`. If a trial at half that zoom still overflows, the
render fails rather than clipping the report. Otherwise Kumihan refines
the scale with up to ten more layout trials. This costs more than a single
render. Check readability and page breaks before using it in production.
It does not fix invalid HTML, missing glyphs or unsupported CSS.

### Fonts

Use standalone static TrueType fonts with a Unicode `cmap` format 4 or 12 table.
For CSS `font-family` lists ending in `sans-serif`, `serif`, `monospace` or
`system-ui`, the supplied font and its variants serve as the generic fallback.
Kumihan does not search for installed fonts or download named faces.
With `html_defaults: :browser`, the family name from the regular font's
Unicode name records or an alias declared by `@font-face` also works
without a generic fallback. Kumihan does not read the `src` URL,
data URI, or local font. Supply matching static faces to preserve text metrics.
Other lists without a supported generic fallback follow the unsupported CSS policy.

Choose fonts that permit embedding. By default, Kumihan compresses and
embeds one subset per font for the whole document, including the components
of composite glyphs. If the font prohibits subsetting, Kumihan embeds the
full font instead. To force full embedding, pass `subset: false` to
`Kumihan.render` or use `--no-subset` on the CLI. Each face must cover the characters drawn with it.

For a collection containing static CID-keyed CFF1 faces, select each face
by its zero-based index. Only the selected CFF programs are embedded, but
they are not subsetted. Full embedding requires explicit opt-in and can
increase the PDF size considerably.

```ruby
Kumihan.render(html, font_path: "regular.ttc", bold_font_path: "bold.ttc",
               font_indices: { regular: 0, bold: 1 }, subset: false)
```

The CLI equivalents are `--font-index`, `--bold-font-index`, and
`--italic-font-index` with `--no-subset`. Omit the index for standalone
TrueType fonts. TrueType-outline collections and CFF2 are not supported.

Unsupported markup, missing glyphs, and text that cannot fit a cell's
content width raise `Kumihan::Error`.

To continue when a character is missing, pass `missing_glyph: :notdef`
to `Kumihan.render`. This uses the font’s missing-glyph symbol (which may
be blank) and preserves the original character in the PDF text mapping.
The default is `missing_glyph: :raise`. This is not font fallback.

### Logos

Use a Base64 data URI (`data:image/png;base64,...` or
`data:image/jpeg;base64,...`) directly in HTML, or set `asset_root:` to
read local files. Both `images/logo.png` and `/images/logo.png` resolve
under that directory, not the current working directory or filesystem root.

```ruby
html = '<p style="text-align: right"><img src="/images/logo.png" width="120"></p>'
pdf = Kumihan.render(html, font_path: font_path, asset_root: Rails.public_path)
```

Outside Rails, pass a directory such as `asset_root: "./public"`. For the CLI:

```sh
bundle exec kumihan report.pdf --html report.html --font font.ttf --asset-root ./public
```

The Ruby API resolves each distinct `src` once per document, in this order:

1. An exact key in `images:`, for example `images: { "logo" => logo_bytes }`.
2. A Base64 PNG or JPEG data URI.
3. An optional `image_resolver:` callable. Return binary bytes or `nil` to continue.
4. A regular file under `asset_root:`, if configured. Missing images raise `Kumihan::Error`.

```ruby
resolver = ->(src) { attachment.download if src == "company-logo" }
pdf = Kumihan.render('<img src="company-logo">', font_path: font_path, image_resolver: resolver)
```

Kumihan does not fetch URLs. Treat `src` as untrusted in your resolver:
only load approved assets. Use a trusted, read-only asset directory. Paths
containing `..` components and symlinks pointing outside it are rejected.
Each image is limited to 10 MiB of binary data.

Use a standalone `img` or mix it with text and `br` directly inside a paragraph. Numeric `width`
and `height` attributes are pixels. Omit one to preserve the aspect ratio.
CSS `max-width` and `max-height` shrink the resulting image proportionally
without enlarging it. Both accept absolute lengths; `max-width` also accepts
percentages of the containing block's content width.

```html
<img src="logo" style="max-width: 100%; max-height: 60px">
```

An image directly inside a `td` or `th` shares the text baseline and wraps
as one unit. Use `max-width: 100%` to fit it within the cell content area.

Use 8-bit grayscale or RGB JPEG (baseline or progressive) or non-interlaced
8-bit grayscale or RGB PNG with optional alpha, up to four million pixels.
Palette PNGs and color-key transparency are not supported.

## HTML and CSS support

Pass a UTF-8 HTML fragment or an XML-compatible document with a `body`.
The surrounding `html` tag may be omitted when the document starts with `head` or `body`.
An optional `head` may contain `style`, `title`, and `meta`.

- Close all non-void tags. `br`, `hr`, `img` and `meta` accept either void or self-closing syntax.
- Use XML character references or `&nbsp;`, `&yen;`, `&euro;`, `&pound;`, `&cent;`, `&copy;`, `&reg;`. For other named
  references, use the Unicode character or a numeric reference instead.
- Provide CSS separately, embed a top-level `style` block, or use inline styles.
  JavaScript and browser layouts such as flexbox and grid are not supported.

A paragraph or flat list directly inside a paragraph starts a separate
block. Text before and after the list stays in document order. This is a
limited accommodation for template helpers, not HTML5 error recovery.
Unknown elements still raise an error.

### External CSS

Pass CSS **text** to the Ruby API, not a filename. In Rails or Sinatra,
let the application resolve its own assets and supply the compiled CSS.

```ruby
css = File.read("report.css", encoding: "UTF-8")
pdf = Kumihan.render(html, font_path: font_path, css: css, zoom: 1.0)
```

The CLI takes a **file path** instead:

```sh
bundle exec kumihan report.pdf --html report.html --css report.css --font font.ttf --zoom 1.0
```

External CSS comes before embedded styles in source order. At equal importance
and specificity, the template's rules win. Kumihan does not fetch linked stylesheets.

### Migrating existing stylesheets

By default, unsupported CSS declarations raise `Kumihan::Error`.
With `html_defaults: :browser`, unsupported declarations in stylesheet rules
are reported when the rule first matches a styled element. Syntax errors
still raise even for unused rules. Screen font smoothing and text adjustment
do not affect print; `body { height: 100% }` leaves pagination content-driven.

Use `:warn` to skip unsupported properties and values while reviewing
the resulting PDF. Warnings go to standard error unless you provide a callback.

```ruby
pdf = Kumihan.render(
  html,
  font_path: font_path,
  unsupported_css: :warn,
  on_warning: ->(warning) { Rails.logger.warn(warning.message) }
)
```

Zero line height, negative absolute margins and unsupported page rules follow
this policy. A single unqualified `@page` rule with explicit absolute margins
on all four sides sets the body origin, width and pagination margins instead
of the API defaults or overrides. Configure paper dimensions in Ruby;
`size: A4` requires A4 portrait. With an embedded font, `@bottom-left`,
`@bottom-center` and `@bottom-right` accept `content` with quoted strings,
`counter(page)` and `counter(pages)`. Set `font-size` on `@page` for the footer
or style individual margin boxes with font size, color and letter spacing.
With this rule an explicit `body` adds an 8px default inset inside the page
area. Use `body { margin: 0 }` to remove it. Without an HTML doctype the
first paragraph or heading loses its default top margin at the body edge.
In the default report mode, fragments without a body do not add this inset.
With `@page`, the default paragraph and table line height is rounded to
the nearest CSS pixel, never below the font size. Explicit line heights
retain fractional precision.

Screen-only media
blocks (`@media screen` or `@media only screen`, optionally with simple
`and (...)` conditions) are skipped for print. Mixed media lists are not supported.

Use `:ignore` to skip the same declarations silently. The CLI accepts
`--unsupported-css raise`, `--unsupported-css warn`, or `--unsupported-css ignore`
with `--html`. In relaxed modes, unsupported pseudo-classes and pseudo-elements are skipped
without dropping other selectors in the same list. Malformed CSS, unsupported
combinators, HTML errors and layout failures still raise errors.

When migrating from wkhtmltopdf, compare the same rendered HTML and font
with a fixed page size. For example:

```sh
bundle exec kumihan report.pdf --html report.html --css report.css --font font.ttf \
  --page-width 210mm --page-height 297mm --zoom 1.0 --unsupported-css warn
```

Check the longest labels and the page containing the totals first. A matching
zoom does not guarantee identical line breaks. Replace browser positioning
with [two-item rows](#horizontal-layout) where appropriate, then switch back
to strict mode to catch unexpected stylesheet changes.

### Styling a report

An HTML doctype may be followed by comments before the root element.
Browser mode accepts legacy `cellpadding` and `cellspacing` pixel hints
and skips empty tables. Prefer CSS for new templates.

```html
<style>
  h1 { text-align: center; font-size: 24pt }
  .amount { text-align: right }
</style>
<h1>請求書</h1>
<table>
  <thead><tr><th>品名</th><th>金額</th></tr></thead>
  <tbody><tr><td>制作費</td><td class="amount">36,000 円</td></tr></tbody>
</table>
```

### Selectors and precedence

Use tags, classes, IDs, or a combination of them. Separate selectors with
commas to share a rule. A space matches descendants; `>` matches only
direct children. Use `:first-child`, `:last-child` or `:nth-child(2)` for
sibling positions. These tests count as classes for specificity and can
be negated, for example `tr:not(:last-child)`. Use an integer, not a formula.

```css
.report .amount, #total { text-align: right }
table > tbody > tr > td.item.wide { font-size: 14pt }
tfoot tr:first-child td { border-top: 1px solid black }
```

For each property, `!important` beats a normal declaration. Within the same
priority, inline styles win, then selectors are ranked by the number of
IDs, classes, and tags, in that order. Later declarations break ties.
An explicit declaration always wins over an inherited value.

A leading `@charset "UTF-8";` is accepted. Define document-wide literal
values in `:root` and reference them with `var(--name)`. Scoped variables
and recursive expansion are not supported. Other unsupported pseudo-classes
and pseudo-elements raise by default.

### Default styles

HTML headings and table header cells are bold by default. Heading sizes
from h1 to h6 are 2, 1.5, 1.17, 1, 0.83 and 0.67 times the parent font size.
Paragraphs have top and bottom margins equal to their font size. Heading
margins are 0.67, 0.83, 1, 1.33, 1.67 and 2.33 times their own font size.

In normal block flow, adjacent vertical margins use the larger value, not
the sum. In browser mode, this also applies to adjoining absolute vertical
margins between a container and its first or last child, and through empty
paragraphs and divs. Padding or a border separates margins on that edge.
This is not full CSS margin collapsing. To take full control of spacing and weight:

```css
p, h1, h2, h3, h4, h5, h6 { margin: 0 }
h1, h2, h3, h4, h5, h6, th { font-weight: normal }
```

These defaults apply to HTML, not the low-level Ruby drawing methods.

### Sizes and spacing

CSS lengths accept pt, px, mm, cm, and in (1px = 0.75pt). A percentage `font-size` uses
the parent font size. A unitless `line-height` is inherited as a multiplier:
`1.4` gives a 14pt line height for 10pt text and 28pt for 20pt text.

```css
p.total {
  width: 80%;
  margin: 0 auto;
  padding: 4px 8px;
  border-bottom: 2px solid #333;
}
```

For headings and paragraphs, percentage widths use the available layout
width. Horizontal `auto` margins share the space left after width, padding,
borders, and fixed margins. Use one to four values for `margin` and `padding`
in CSS order (top, right, bottom, left), or set a side such as `padding-left`.
Percentage margins on all four sides use the parent content width.
Paragraphs without a CSS width fit their margins, padding and borders inside the available width, including at the root.
Use `box-sizing: border-box` on a div or paragraph to include padding and
borders in its declared width. Margins remain outside the box.

Use `border: solid 1px #ccc`, individual edges, or `border: 0` to remove a border.
After zoom, positive CSS border widths round down to whole CSS pixels, with
a minimum of 1px (0.75pt). For example, at normal zoom a 1pt border occupies
0.75pt in both layout and drawing. Direct Ruby drawing keeps exact point widths.

| Element | Supported styles and behavior |
| --- | --- |
| `div` | Passes on text color, weight, `font-size`, `line-height`, and `text-align`. Loose text and inline runs become paragraphs. Supports width, margin (including horizontal auto), padding, borders and background color. Box decorations repeat on each page containing children. |
| `ul`, `li` | Flat lists of inline content. Each item starts with a bullet (U+2022), which the font must cover. |
| `u` | Underlines each line of the enclosed text, including wrapped lines. |
| `h1` to `h6`, `p` | Text properties, content width, margins, padding, borders, and background color. |
| `br` | Ends the current text line. A trailing break does not add another line; consecutive breaks preserve blank lines. |
| `hr` | Horizontal rule in block flow. Defaults to a 1px top border with 6pt vertical margins. |
| `label` | Inline text, without form controls. |
| `address` | An italic block in the document flow or a table cell. |
| `span` in browser mode | A block span starts a new block in a container. A span wrapping a cell's content can set text metrics and padding. |
| `div` in a heading or table cell | Starts a separate line unless styled with `display: inline`. |
| `strong` or `b`, `em` or `i` | Bold uses a supplied font or a synthetic stroke. Italic falls back to regular. The innermost face wins when nested. |
| `a` | Browser mode draws links with `href` in blue with an underline. Override with `color` or `text-decoration: none`. No URL fetching or PDF link annotation. |
| `small` | Defaults to 80% of the surrounding font size, on the same baseline |
| `span`, `th`, `td` | `white-space: nowrap` keeps text together but respects explicit breaks. Runs wider than a full line wrap as a last resort. |

Text, backgrounds and borders accept three- or six-digit hex, `black`, `white`, or `rgb(0, 128, 255)`.
Browser mode can blend an `rgba()` text color with a solid background.
Padding and border widths also accept `em` relative to the element font size. `font-weight` accepts
`normal`, `bold`, or multiples of 100 from 100 to 900 (600 and above use bold).
ASCII letters and digits stay together
when the word fits on a line.

Loose text in the main flow outside layout boxes uses the regular font's
ascent, descent and line gap for automatic line spacing. Set `line-height`
explicitly for consistent spacing across fonts and nested boxes.

Text properties also inherit through tables. Child declarations override
inherited values. Alignment accepts `left`, `center`, or `right`.
`text-transform` accepts `uppercase`, `lowercase`, or `none`. Case conversion
uses Ruby's locale-independent Unicode rules before measuring and wrapping.
For headings, paragraphs, and cells, use `background-color` or a color-only
`background` with `#RGB`, `#RRGGBB`, or `transparent`.

### Tables

Without a `thead`, a first row containing only `th` cells becomes the
repeating header. It can appear directly in `table` or inside `tbody`.
At least one body row is required. Rows can mix `th` and `td` cells.
Use an explicit `thead` for multiple heading rows. They repeat together
and must fit on a page with the start of the body.
For existing templates, a single `div` wrapping one or more `tr` elements
is accepted directly inside `table`, `thead`, `tbody`, or `tfoot`. It preserves
CSS ancestry and inherited styles without creating a layout box. Nested
wrappers and non-row content are rejected.

A cell can contain one nested table as its only content. The nested table
must fit on one page and cannot contain another table. For mixed text,
headings in a cell retain their own size and vertical margins.

- **Columns:** Set CSS `width` on a single-column `th` or `td`. Other columns
  share the remaining space.
  A width on a spanning cell is shared by its unspecified columns after
  subtracting specified widths and internal spacing. Narrower spans go first.
  A leading `col` or `colgroup` can specify CSS width or an HTML percentage
  width. Column widths take priority over cell widths. Use `span` to repeat
  a column, or nest columns inside a group without `span`.
  With `table-layout: fixed`, only the first row supplies cell widths.
  With `table-layout: auto`, unspecified columns share space by content
  width when their unwrapped lines fit, otherwise equally.
  With `@page`, tables without column widths or spanning cells distribute
  space proportionally to each column's widest line (including padding
  and borders) when all columns fit without wrapping.
  In browser mode, columns without a specified width share the remaining
  space in the same way. Only single-column cells contribute to this measurement.
  When every column has a percentage and the table has a specified width,
  browser mode scales the shares to fit. In auto layout, the last column
  can reserve enough room for its longest word before earlier shares shrink.
  Use `colspan` and `rowspan` together or separately (positive integers up to
  1000). Omit cells covered by a span. A span must stay within its row group.
  Overlaps and incomplete rows raise an error.
- **Percentages:** CSS and HTML widths on `table` are relative to the
  available width. On cells it is relative to the table. CSS width takes precedence.
- **Cell sizing:** On a table with a specified width and unspecified columns,
  a CSS cell width excludes padding and borders when space permits. Cells
  with HTML width attributes, fully specified columns and unsized tables
  retain outer widths. By default,
  `height` sets a minimum content height. Set `box-sizing: content-box`
  to exclude padding and borders from both dimensions, or `border-box`
  to include them in both.
- **Separate borders:** Use `border-collapse: separate` or `border-spacing`
  to space cells without an implicit grid. One length sets both gaps; two
  set horizontal then vertical gaps. This is the default in browser mode
  (2px spacing, 1px cell padding). Collapsed tables disregard spacing.
  A row background fills its cells unless a cell specifies its own color.
  Tables accept vertical margins. Rows stay together when they fit a fresh
  page, including with `page-break-inside: avoid`. A `tfoot` styled as
  `table-row-group` remains in normal flow.
- **Text:** Cells support `font-size`, `line-height`, and `text-align`.
  CSS alignment overrides the legacy `align` attribute.
- **Padding:** Set one to four `padding` values or override individual sides with
  `padding-top`, `padding-right`, `padding-bottom`, and `padding-left`.
- **Borders:** Use `border: 1pt solid`, `border: none`, or `border-color: #ccc`.
  Individual edges such as `border-bottom: 3pt double #ccc` override the
  uniform border when declared later. Borders on `tr` apply to its cells
  unless the cell specifies its own edge.
- **Shared borders:** Set `border-collapse: collapse` on tables, including
  merged cells. Across a merged side, the strongest stroke applies to the
  entire connected edge. Cells then default to 1px padding and no border.
  Adjacent cells share the wider stroke; double wins a tie over solid.
  Table borders apply to the perimeter. A single-length `border-radius`
  has no effect in this mode. Zero-width borders can use `transparent`.

Header cells default to centered text unless alignment is specified or inherited.
Body cells default to left alignment.

Set `valign="top"`, `middle`, or `bottom` on a row or cell.
The default is `top` in report mode and `middle` in browser mode.
Cell CSS `vertical-align: top | middle | bottom` takes precedence over these attributes.
The cell setting takes precedence.

Paragraphs and headings directly inside cells start a separate line and use the cell's
text style. Inline `span`, `strong`, `b`, `em`, `i` and `small` support CSS
`font-size`, including percentages relative to their parent. Larger inline
text expands its own line and participates in page breaks.

### Horizontal layout

For two opposite edges of a report row, use a div with two children:

```html
<style>
  .total { margin: 8pt auto; padding: 4pt 8pt; border-top: 1pt solid #333 }
  .total > .label { float: left }
  .total > .amount { float: right }
</style>
<div class="total">
  <span class="label">Subtotal</span>
  <span class="amount">1,200</span>
</div>
```

A relative div can instead use `position: absolute; right: 0` on the
second child. Without `top`, it normally starts below the first child.
In browser mode, if the first child is an inline block, both children
share the row. Set `top: 0` for explicit top alignment in either mode.

In browser mode, a single right float inside a div occupies its own row.
Within a floated column or an inline-block `div`, a direct `p` with
`display: inline-block` and no explicit width fits its text up to the
available width. A bottom border follows the text rather than spanning
the column. The inline-block `div` can also stand alone.
In a pair, an auto-sized left item uses at most the space left by the
right item. Use `max-width` to wrap long labels while keeping the price
on the first line. An inline-block column containing text paragraphs can
omit its width. A grouping div can use `overflow: hidden` for compatibility;
Kumihan does not clip overflowing content.

A top-level right float pairs with the next text block.
Browser mode also accepts two adjacent, explicitly sized left floats.
A plain empty `div` with a forced page break separates adjacent blocks
without creating a trailing blank page. Empty boxes with borders, padding
or a fixed height retain their geometry, so a bottom border can draw a rule.
A paragraph can also pair one direct `span` with `float: right` and
the remaining inline text, inside the paragraph's padding.
Give a column containing several blocks (such as a logo and address)
an explicit width. For floats and `top: 0`, both sides must fit side by
side on one page, and reserve the taller side's height. This is not
general floating, overlapping, or text wrapping around a box.

Direct children of a paragraph or div can use `display: inline-block` for
short, top-aligned text boxes. Use `margin-left` on a direct span to add
space. Items wrap as units; each resulting line must fit on one page.

Nonnegative `letter-spacing` affects wrapping and PDF character advances.
In undecorated HTML paragraphs, an unbroken word may exceed the declared
width if it fits within the parent and page. Cell text and bordered or
background-filled paragraphs stay constrained. Use `overflow-wrap: anywhere`
to split oversized words or `word-break: break-all` to break within words
even when the word would fit on a fresh line.

## Pagination

| Content | What happens at a page break |
| --- | --- |
| Headings and paragraphs | Move intact if they fit on a fresh page. Longer blocks split between lines. |
| Split blocks | Vertical margins surround the whole block. Fragments repeat padding, borders and background. The fill covers padding but not margins. A paragraph avoids leaving one final line alone when both pages can hold at least two lines. |
| Table rows | Rows move intact when possible. A row too tall for a fresh page splits between lines. |
| Rows connected by `rowspan` | Move together if they fit on a fresh page. Larger groups split at row boundaries, then between lines for oversized rows. Split cells start at the top on continuation pages and retain side borders and backgrounds. |
| `thead` | Repeats on each page of the table. Use `display: table-row-group` to show it only once. |
| `tfoot` | One footer follows the body regardless of source order. Its rows repeat together on every table page. Use `tfoot { display: table-row-group }` to paginate them once as body rows. |

Use `page-break-inside: avoid` on a div, paragraph or table to move it to a
fresh page if necessary. Taller blocks still split. Explicit breaks take priority.

On body rows, `page-break-before: always` and `page-break-after: always`
force a page boundary between adjacent rows, even within a row span.
The table keeps its column widths and repeats its header and footer as usual.

To force a break between blocks, set `page-break-before: always` or
`page-break-after: always` on a heading, paragraph, or table.

## Development

```sh
bin/setup
bundle exec rake
```

The default task runs the tests and RuboCop. Use `bin/console` to experiment
or run the CLI directly with `ruby -Ilib exe/kumihan --help`.

## Contributing

[Bug reports and pull requests](https://github.com/morihirok/kumihan) are welcome.
Use synthetic data in reproductions and follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

[MIT](LICENSE.txt)
