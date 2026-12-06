# Kumihan

TODO: Delete this and the text below, and describe your gem

Welcome to your new gem! In this directory, you'll find the files you need to be able to package up your Ruby library into a gem. Put your Ruby code in the file `lib/kumihan`. To experiment with that code, run `bin/console` for an interactive prompt.

## Installation

TODO: Replace `UPDATE_WITH_YOUR_GEM_NAME_IMMEDIATELY_AFTER_RELEASE_TO_RUBYGEMS_ORG` with your gem name right after releasing it to RubyGems.org. Please do not do it earlier due to security reasons. Alternatively, replace this section with instructions to install your gem from git if you don't plan to release to RubyGems.org.

Install the gem and add to the application's Gemfile by executing:

```bash
bundle add UPDATE_WITH_YOUR_GEM_NAME_IMMEDIATELY_AFTER_RELEASE_TO_RUBYGEMS_ORG
```

If bundler is not being used to manage dependencies, install the gem by executing:

```bash
gem install UPDATE_WITH_YOUR_GEM_NAME_IMMEDIATELY_AFTER_RELEASE_TO_RUBYGEMS_ORG
```

## Usage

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

To render an HTML fragment, use `--html PATH` with `--font PATH`.
Pass UTF-8 markup with closed tags and `<br />` for line breaks.
You can interleave headings, paragraphs, and tables. Tables break between
rows. Headings and paragraphs that fit on a fresh page move as whole
blocks when necessary. Longer blocks split between lines, repeating any
margin, padding, and border on each fragment.
Set `display: table-row-group` on `thead` to show the header only on the
first page of its table.
Use `--page-margin-top` and `--page-margin-bottom` to set pagination margins
in pt. The top margin applies to new pages created by layout, and `--y`
sets the first block's position.
Use `--page-width` and `--page-height` to select a custom paper size in pt.
For 80 × 190 mm, use 226.77 × 538.58 pt.
Set `page-break-before: always` or `page-break-after: always` on headings,
paragraphs, or tables to start a new page between blocks.
Headings and paragraphs accept inline `font-size` and `line-height` in pt,
and `text-align` with `left`, `center`, or `right`.
They also accept content `width`, uniform `margin` and `padding`,
and borders such as `border: 1pt solid`.
Set `width` on a `th` or `td` to set its column width, including
cell padding. Other columns share the remaining table width.
Use inline `text-align` on a `th` or `td` to align the text in that cell.
Use `colspan` to merge adjacent columns. Set CSS column widths on cells
that span a single column.
Table cells accept `background-color` with `#RGB`, `#RRGGBB`, or `transparent`.
The `background` shorthand accepts the same color-only values.
Cells also accept uniform `padding` and `border`, such as
`padding: 2pt; border: 1pt solid` or `border: none`. Their widths
include padding and any explicit border.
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

Bug reports and pull requests are welcome on GitHub at https://github.com/[USERNAME]/kumihan. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/[USERNAME]/kumihan/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the Kumihan project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/[USERNAME]/kumihan/blob/main/CODE_OF_CONDUCT.md).
