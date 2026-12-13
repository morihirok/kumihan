# Kumihan

Kumihan is a pure Ruby library and command-line tool for generating Japanese
report PDFs from a limited subset of HTML and CSS. It is designed for
documents such as invoices, delivery notes, and receipts.

## Installation

Kumihan requires Ruby 4.0 or later. To install it from GitHub, add this to
your Gemfile and run `bundle install`:

```ruby
gem "kumihan", git: "https://github.com/morihirok/kumihan.git"
```

## Usage

### Ruby API

`Kumihan.render` accepts generated HTML and returns a binary PDF string.
Supply a TrueType font that covers the text in the report.

```ruby
require "kumihan"

pdf = Kumihan.render("<h1>請求書</h1><p>No. 123</p>", font_path: "/path/to/font.ttf")
File.binwrite("invoice.pdf", pdf)
```

For a Rails controller that already renders a template to HTML, replace
the PDF generation call and keep the application responsible for the response:

```ruby
html = render_to_string(template: "invoices/show", formats: [:html], layout: false)
pdf = Kumihan.render(html, font_path: Rails.root.join("fonts", "report.ttf"))
send_data pdf, filename: "invoice.pdf", type: "application/pdf", disposition: "inline"
```

In Sinatra, call the same API with `erb(:invoice, layout: false)`, set
`content_type "application/pdf"`, and return the PDF string from the route.

Optional keywords are `page_width:`, `page_height:`, `page_margin_top:`,
`page_margin_bottom:`, `x:`, `y:`, `width:`, and `size:`. Measurements
are in pt. `x:` and `y:` position the first block in PDF coordinates
(the origin is at the bottom left) and must be within the page. Without an
explicit `y:`, the first block starts at 720 pt or the top margin, whichever
is lower. Rendering errors such as unsupported markup or missing glyphs
raise `Kumihan::Error`.

The input may be an HTML fragment or an XML-compatible `html` document
with a `body` and optional `head` containing `style`, `title`, or `meta`.
Close all non-void tags. Both `<br>` and `<meta ...>` also accept XML-style
self-closing forms. Review the supported
HTML/CSS subset below when migrating a wkhtmltopdf template. Styles must be
embedded or inline, and the font is supplied explicitly.
Report text accepts XML character references and `&nbsp;` (U+00A0). Other
named references are rejected; use a Unicode character or numeric reference
instead.

### CLI

Generate a small PDF from the command line:

```bash
bundle exec kumihan tmp/hello.pdf --text "Hello Kumihan"
```

During development, you can run the executable directly from the repository:

```bash
ruby -Ilib exe/kumihan tmp/hello.pdf --text "Hello Kumihan"
```

To draw Japanese text, supply a standalone static TrueType font with a Unicode
`cmap` format 4 table and the glyphs used in the text:

```sh
ruby -Ilib exe/kumihan tmp/japanese.pdf --font /path/to/font.ttf --text "請求書 No. 123"
```

The CLI embeds the entire font once per document. Use a font that permits
embedding.

To render HTML from a file, use `--html PATH` with `--font PATH`.
Pass UTF-8 markup with closed non-void tags and `<br>` or `<br />` for line breaks.
You can interleave headings, paragraphs, and tables. Tables break between
rows. Headings and paragraphs that fit on a fresh page move as whole
blocks when necessary. Longer blocks split between lines, repeating any
margin, padding, and border on each fragment.
A single `tfoot` is rendered after the body rows, even if it appears before
them in the source. Its rows paginate like body rows and are never repeated.
Set `display: table-row-group` on `thead` to show the header only on the
first page of its table.
Use `--page-margin-top` and `--page-margin-bottom` to set pagination margins
in pt. The top margin applies to new pages created by layout and limits the
default starting position for HTML. `--y` overrides that starting position.
Use `--page-width` and `--page-height` to select a custom paper size in pt.
For 80 × 190 mm, use 226.77 × 538.58 pt.
Set `page-break-before: always` or `page-break-after: always` on headings,
paragraphs, or tables to start a new page between blocks.
Headings and paragraphs accept inline `font-size` and `line-height` in pt,
and `text-align` with `left`, `center`, or `right`.
Supported CSS lengths also accept pixels (`1px = 0.75pt`).
They also accept content `width`, uniform `margin` and `padding`,
and borders such as `border: 1pt solid`.
Use `margin-top` and `margin-bottom` to override the vertical sides of the
uniform margin. These margins are included when measuring each page fragment.
Headings and paragraphs accept `background-color` (or `background`) with
`#RGB`, `#RRGGBB`, or `transparent`. The fill includes padding but excludes
the margin, and is painted on each page fragment.
Set `width` on a `th` or `td` to set its column width, including
cell padding. Other columns share the remaining table width.
The HTML `width` attribute accepts percentages on `table`, `th`, and `td`.
A table percentage is relative to the available layout width, and a cell
percentage is relative to the table width. CSS `width` in pt takes precedence.
Use inline `text-align` on a `th` or `td` to align the text in that cell.
Direct `h1` through `h6` children of a cell start a separate line from
adjacent content. These headings use the cell's text style. `strong` and
`em` use optional bold and italic TrueType fonts when supplied, or the
regular font otherwise. Pass `bold_font_path:` and `italic_font_path:` to
`Kumihan.render`, or use `--bold-font` and `--italic-font` in the CLI.
Each supplied font needs to cover the characters drawn with it. Nesting
`strong` and `em` uses the innermost face, not a combined bold italic face.
`small` uses 80% of the surrounding font size on the same baseline.
A `class` attribute is accepted on these inline elements and cell
headings, but its styles are not applied there. The only supported inline
`style` on these elements is `white-space: nowrap` on a `span`. It keeps
that span together during automatic wrapping, preserves explicit line
breaks, and reports an error if the unbreakable text is too wide.
The legacy `align` attribute also accepts `left`, `center`, or `right`;
an explicit CSS `text-align` on the cell takes precedence.
Use `colspan` to merge adjacent columns. Set CSS column widths on cells
that span a single column.
Table cells accept `background-color` with `#RGB`, `#RRGGBB`, or `transparent`.
The `background` shorthand accepts the same color-only values.
Cells also accept uniform `padding` and `border`, such as
`padding: 2pt; border: 1pt solid` or `border: none`. Their widths
include padding and any explicit border.
Use `padding-top`, `padding-right`, `padding-bottom`, and `padding-left`
to override the corresponding sides of a cell's uniform padding.
A table cell must be wide enough for each line after wrapping; text that
cannot fit in the cell's content width is reported as an error.
Use `border-color: #ccc` to set a cell's stroke color.
Cell edges accept `border-top`, `border-right`, `border-bottom`, and
`border-left` with values such as `3pt double #ccc`, `1pt solid`, or
`none`. An edge overrides the uniform cell border. If only individual
edges are specified, the other edges are left open.
Top-level `<style>` blocks support single tag and class selectors for
headings, paragraphs, and cells. Class rules override tag rules, and inline
styles override both. Later rules win at the same priority.
Text size, line height, and alignment inherit through div containers and table
structures. A child's own declarations take precedence over inherited values.
Cells also accept font-size and line-height. Div containers accept these three
text properties; their own box styles are not yet supported.
Render ERB in your application before passing the generated HTML to Kumihan.

```sh
ruby -Ilib exe/kumihan tmp/report.pdf --font /path/to/font.ttf --html examples/report.html
```

The [invoice example](examples/invoice.html) shows wrapped item descriptions,
repeating table headings, right-aligned amounts, and totals after the last
row. Use the full Japanese font, such as Zen Kaku Gothic New Regular.

```sh
bundle exec kumihan tmp/invoice.pdf --font /path/to/ZenKakuGothicNew-Regular.ttf --html examples/invoice.html
```

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release`, which will create a git tag for the version, push git commits and the created tag, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

Bug reports and pull requests are welcome on [GitHub](https://github.com/morihirok/kumihan).
Use synthetic data in examples that reproduce an issue.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting with the project is expected to follow the
[code of conduct](CODE_OF_CONDUCT.md).
