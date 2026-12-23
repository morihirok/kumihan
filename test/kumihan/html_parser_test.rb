# frozen_string_literal: true

require "test_helper"

class KumihanHtmlParserTest < Minitest::Test
  def test_list_in_a_paragraph_keeps_surrounding_text_and_item_order
    html = "<p>Start<br><ul><li>One</li><li>Two</li></ul>End</p>"
    assert_equal(["Start", "\u2022 One", "\u2022 Two", "End"], parser.parse(html).map { |block| block.text.to_s })
    assert_raises(Kumihan::Error) { parser.parse("<p><unknown>Text</unknown></p>") }
  end

  def test_sole_cell_span_adds_padding_without_replacing_the_cell_insets
    css = "td {padding:4pt} span {padding-right:3pt;font-size:9pt;color:#008000}"
    cell = browser_cell("<span>A</span>", css)
    assert_equal 7, cell.padding_edges[:padding_right]
    assert_equal 9, cell.font_size
    assert_equal "A", cell.text.to_s
  end

  def test_empty_block_in_a_cell_span_separates_lines
    cell = browser_cell("<span>A<div></div><span>B</span></span>", "")
    assert_equal "A\nB", cell.text.to_s
  end

  def test_browser_block_span_keeps_the_parent_background_for_translucent_text
    css = "div {background:#000} span {display:block; font-style:normal; color:rgba(255,0,0,0.5);padding-bottom:3pt}"
    html = "<div><span>A</span>B</div>"
    container = Kumihan::Html::Parser.new(css:, html_defaults: :browser).parse(html).first.children.first
    assert_equal %w[A B], container.children.map(&:text)
    style = container.children.first.style
    assert_equal [0.5, 0, 0], style[:color]
    assert_equal 3, style[:padding_bottom]
  end

  def test_address_is_a_separate_italic_block_in_browser_cells
    text = browser_cell("A<br><address>B<br>C<br></address>D", "").text
    assert_equal "A\nB\nC\nD", text.to_s
    assert_equal :italic, text.lines[1].first.spans.first.face
    assert_equal ["D"], text.lines.last
  end

  def test_address_preserves_nested_emphasis
    paragraph = parser.parse("<address>A<strong>B</strong></address>").first
    assert_equal(%i[italic bold], paragraph.text.lines.first.map { |unit| unit.spans.first.face })
  end

  def test_browser_table_attributes_are_presentation_hints
    parser = Kumihan::Html::Parser.new(html_defaults: :browser)
    html = <<~HTML
      <table cellpadding="4" cellspacing="0"><tbody><tr>
        <td>A</td><td style="padding:0">B</td>
      </tr></tbody></table>
    HTML
    table = parser.parse(html).first.children.first
    assert_equal [0, 0], table.style[:border_spacing]
    assert_equal [3, 0], table.rows.first.map(&:padding)
  end

  def test_browser_table_spacing_override_and_invalid_padding
    browser = Kumihan::Html::Parser.new(html_defaults: :browser)
    html = '<table cellspacing="2" style="border-spacing:3pt"><tr><td>A</td></tr></table>'
    assert_equal [3, 3], browser.parse(html).first.children.first.style[:border_spacing]
    assert_raises(Kumihan::Error) { browser.parse('<table cellpadding="-1"></table><p>A</p>') }
  end

  def test_browser_skips_empty_tables_but_not_malformed_rows
    browser = Kumihan::Html::Parser.new(html_defaults: :browser)
    assert_equal browser.parse("<p>A</p>"), browser.parse("<table> </table><p>A</p>")
    assert_raises(Kumihan::Error) { browser.parse("<table>missing row</table><p>A</p>") }
    assert_raises(Kumihan::Error) { parser.parse("<table></table><p>A</p>") }
  end

  def test_document_comments_can_surround_the_html_doctype
    document = "<!-- start -->\n<!doctype html>\n<!-- author --> <!-- version -->\n<html><body><p>A</p></body></html>"
    assert_equal parser.parse("<p>A</p>"), parser.parse(document)
    assert_raises(Kumihan::Error) { parser.parse("<!doctype html><!-- note --><p>A</p>") }
    assert_raises(Kumihan::Error) { parser.parse("<!doctype html><!-- note --><!doctype html><body/>") }
  end

  def test_fixed_layout_prefers_columns_then_first_row
    table = parser.parse(<<~HTML).first
      <table style="table-layout:fixed">
        <colgroup style="width:40pt"><col><col style="width:50pt"></colgroup>
        <col span="2">
        <tr><td style="width:60pt">A</td><td>B</td><td style="width:70pt">C</td><td>D</td></tr>
        <tr><td colspan="3">E</td><td style="width:80pt">F</td></tr>
      </table>
    HTML

    assert_equal [40, 50, 70, nil], table.column_widths
    assert_equal "fixed", table.style[:table_layout]
  end

  def test_auto_layout_accepts_percentage_column_groups
    table = parser.parse(<<~HTML).first
      <table style="table-layout:auto"><colgroup span="2" width="25%"></colgroup>
        <tr><td>A</td><td>B</td><td>C</td></tr></table>
    HTML

    assert_equal "auto", table.style[:table_layout]
    assert_equal([50, 50, nil], table.column_widths.map { |width| width&.points(200) })
  end

  def test_rejects_invalid_column_declarations
    ['<col span="0">', '<col span="2">', '<colgroup span="1"><col></colgroup>', "<colgroup><td/></colgroup>"]
      .each do |columns|
        assert_raises(Kumihan::Error) { parser.parse("<table>#{columns}<tr><td>A</td></tr></table>") }
      end
  end

  def test_rowspan_cannot_cross_sections_or_extend_past_the_last_row
    first = '<tr><td rowspan="2">A</td><td>B</td></tr>'
    last = "<tr><td>C</td></tr>"
    assert_raises(Kumihan::Error) { parser.parse("<table>#{first}</table>") }
    assert_raises(Kumihan::Error) { parser.parse("<table><tbody>#{first}</tbody><tfoot>#{last}</tfoot></table>") }
    assert_raises(Kumihan::Error) { parser.parse('<table><tr><td rowspan="0">A</td></tr></table>') }
  end

  def test_row_wrapper_preserves_order_implicit_header_and_styles
    table = parser.parse(<<~HTML).first
      <style>table > div > tr td {font-size:14pt}</style>
      <table><div class="group">
        <tr><th>Heading</th></tr><tr><td>A</td></tr>
      </div><tr><td>B</td></tr></table>
    HTML
    assert_equal "Heading", table.header.first.text
    assert_equal %w[A B], table.rows.flatten.map(&:text)
    assert_equal 14, table.rows.first.first.font_size
  end

  def test_row_wrappers_in_table_sections
    table = parser.parse(<<~HTML).first
      <table><thead><div><tr><th>H</th></tr></div></thead>
      <tbody><div><tr><td>A</td></tr></div></tbody>
      <tfoot><div><tr><td>B</td></tr></div></tfoot></table>
    HTML
    assert_equal "H", table.header.first.text
    assert_equal %w[A B], table.rows.flatten.map(&:text)
  end

  def test_row_wrappers_reject_non_row_content
    row = "<tr><td>A</td></tr>"
    ["", "text#{row}", "#{row}<p>B</p>", "<div>#{row}</div>"].each do |content|
      assert_raises(Kumihan::Error) { parser.parse("<table><div>#{content}</div>#{row}</table>") }
    end
  end

  def test_em_edges_use_final_zoomed_font_size
    css = "td {padding:.5em; border-left:.1em solid black; font-size:20pt}"
    table = Kumihan::Html::Parser.new(css:, zoom: 0.8).parse("<table><tr><td>A</td></tr></table>").first
    cell = table.rows.first.first
    assert_equal 8, cell.padding
    assert_equal [1.5, "solid", [0, 0, 0]], cell.edges[:border_left]
  end

  def test_rgb_and_monochrome_colors
    cell = browser_cell("A", "td {background:white; border-top:1px solid rgb(0, 128, 255)}")
    assert_equal [1, 1, 1], cell.background
    assert_equal [0, 128.fdiv(255), 1], cell.edges[:border_top].last
    assert_raises(Kumihan::Error) { browser_cell("A", "td {color:rgb(0,0,256)}") }
  end

  def browser_cell(content, css)
    html = %(<table><tr><td align="right">#{content}</td></tr></table>)
    Kumihan::Html::Parser.new(html_defaults: :browser, css:).parse(html).first.children.first.rows.first.first
  end

  def test_browser_cell_heading_preserves_metrics
    css = "td {padding:2pt} h3 {margin:3pt 0 5pt; font-size:16pt; font-weight:500}"
    block = browser_cell(" <h3>Title</h3> ", css)
    assert_equal "right", block.align
    assert_equal 16, block.font_size
    refute block.text_style[:bold]
    assert_equal 5, block.padding_edges[:padding_top]
    assert_equal 7, block.padding_edges[:padding_bottom]
  end

  def test_browser_cell_inline_heading_shares_line_with_text
    inline = browser_cell("<h4>Key</h4> (unit)", "h4 {display:inline-block; font-weight:900; margin:0}")
    assert_equal "Key (unit)", inline.text.to_s
    assert_equal :bold, inline.text.lines.first.first.spans.first.face
  end

  def test_inline_cell_divs_share_a_line_but_block_divs_keep_their_breaks
    table = parser.parse(<<~HTML).first
      <style>.inline {display:inline}</style>
      <table><tr><td>A<div class="inline">B</div> <div class="inline"><b>C</b></div>
      <div>D</div>E</td></tr></table>
    HTML
    assert_equal "AB C\nD\nE", table.rows.first.first.text.to_s
  end

  def test_collapsed_table_ignores_radius_and_preserves_zero_transparent_borders
    table = "<table><tr><td>1</td></tr></table>"
    css = "table { border-collapse:collapse; border-radius:3px } td { border:0px solid transparent }"
    cell = parser.parse("<style>#{css}</style>#{table}").first.rows.first.first
    assert(cell.edges.values.all? { |edge| edge.first.zero? })
    assert_raises(Kumihan::Error) { parser.parse('<div style="border-radius:3px">1</div>') }
  end

  def test_zero_spacing_reset_is_neutral_on_inline_text_and_row_groups
    html = "<table><tbody><tr><td><strong>1</strong> <span>2</span></td></tr></tbody></table>"
    table = parser.parse("<style>* { margin:0; padding:0 }</style>#{html}").first
    cell = table.rows.first.first
    assert_equal "1 2", cell.text.to_s
    assert_equal 0, cell.padding
    assert_raises(Kumihan::Error) { parser.parse("<style>strong { padding:1pt }</style>#{html}") }
  end

  def test_trailing_break_ends_the_current_line_without_starting_another
    blocks = parser.parse("<div>A<br> </div><p><b>B</b><br><br> </p><div><br></div>")
    plain, styled, blank = blocks.map(&:text)
    assert_equal "A", plain
    assert_equal "B\n", styled.to_s
    assert_equal [[]], blank.lines
    refute blank.empty?
  end

  def test_collapsed_cells_keep_explicit_padding
    table = parser.parse(<<~HTML).first
      <table style="border-collapse: collapse"><tr><td>1</td><td style="padding:0">2</td></tr></table>
    HTML
    assert_equal [0.75, 0], table.rows.first.map(&:padding)
  end

  COLLAPSED_TABLE = <<~HTML
    <table style="border-collapse: collapse; border: 1.5pt solid">
      <tr><td style="border-right: 1pt solid">1</td>
      <td style="border-left: 3pt solid #abc; padding: 0">2</td></tr>
      <tr><td style="border-top: 3pt solid">3</td><td>4</td></tr>
    </table>
  HTML

  MERGED_TABLE = <<~HTML
    <table style="border-collapse:collapse">
      <tr><td rowspan="2" colspan="2">A</td><td style="border-left:3pt solid">B</td></tr>
      <tr><td>C</td></tr>
      <tr><td>D</td><td style="border-top:1.5pt solid">E</td><td>F</td></tr>
    </table>
  HTML

  def test_collapsed_spans_share_the_strongest_adjacent_edge_only_once
    block, upper, lower, left, middle, right = merged_edges
    assert_equal [1.5, 1.5, 1.5], [block[:border_right], upper[:border_left], lower[:border_left]].map(&:first)
    assert_equal [0.75, 0.75, 0.75], [block[:border_bottom], left[:border_top], middle[:border_top]].map(&:first)
    assert_equal 0, right[:border_top].first
  end

  def test_collapsed_cells_share_the_winning_border
    left, right, below = parser.parse(COLLAPSED_TABLE).first.rows.flatten.map(&:edges)
    assert_equal [1.5, 1.5, 1.5], left.values_at(:border_left, :border_right, :border_bottom).map(&:first)
    assert_equal left[:border_right], right[:border_left]
    assert_equal left[:border_bottom], below[:border_top]
  end

  def test_transforms_decoded_text_before_layout_and_respects_inline_overrides
    paragraph, table = parser.parse(<<~HTML)
      <style>div { text-transform: uppercase } span { text-transform: none }</style>
      <div><p>ab&#99; <span>Code</span> <b style="text-transform: lowercase">XYZ</b></p>
      <table><tr><td>Item</td></tr></table></div>
    HTML
    assert_equal "ABC Code xyz", paragraph.text.to_s
    assert_equal "ITEM", table.rows.first.first.text
    assert_raises(Kumihan::Error) { parser.parse('<p style="text-transform: unknown">A</p>') }
  end

  def test_optional_document_wrapper_preserves_head_styles_and_body_validation
    source = "<head><style>p { font-size: 18pt }</style></head><body><p>Title</p></body>"
    assert_equal parser.parse("<html>#{source}</html>"), parser.parse(source)
    assert_equal parser.parse("<p>X</p>"), parser.parse("<!doctype html><body><p>X</p></body>")
    assert_raises(Kumihan::Error) { parser.parse("#{source}<body><p>Other</p></body>") }
  end

  def test_preserves_heading_blocks_and_inline_labels
    heading, paragraph = parser.parse("<h2><div>Title</div><small>Code</small></h2><p><label>Qty</label> 3</p>")

    assert_equal "Title\nCode", heading.text.to_s
    assert_equal "Qty 3", paragraph.text
  end

  def test_preserves_loose_div_text_around_blocks
    blocks = parser.parse(<<~HTML)
      <div style="font-size: 14pt">
        A <span>B</span><!-- comment --> C
        <p>D</p>
        <div>E</div>
        <b>F</b><br>G
      </div>
    HTML

    assert_equal(["A B C", "D", "E", "F\nG"], blocks.map { |block| block.text.to_s })
    assert_equal([14] * 4, blocks.map { |block| block.style[:size] })
  end

  def test_separates_nested_paragraphs_in_order
    html = "<p>Before<p>One</p><p>Two</p>After</p><p><p>Three</p></p>"

    assert_equal %w[Before One Two After Three], parser.parse(html).map(&:text)
    table = parser.parse("<table><tr><td>#{html}</td></tr></table>").first
    assert_equal "Before\nOne\nTwo\nAfter\nThree", table.rows.first.first.text
  end

  def test_list_items_keep_inline_text_and_inherited_styles
    html = %(<ul style="font-size: 14pt"><li>One</li><li><i>Two</i></li></ul>)
    blocks = parser.parse(html)

    assert_equal(["\u2022 One", "\u2022 Two"], blocks.map { |block| block.text.to_s })
    assert_equal([14, 14], blocks.map { |block| block.style[:size] })
    assert_raises(Kumihan::Error) { parser.parse("<ul><p>One</p></ul>") }
  end

  def test_reads_nested_text_and_explicit_line_breaks
    blocks = parser.parse("<div><h1>A &amp; B</h1><p>One <span>two</span><br />three</p></div>")

    assert_equal %w[h1 p], blocks.map(&:tag)
    assert_equal ["A & B", "One two\nthree"], blocks.map(&:text)
  end

  def test_decodes_character_references_once_without_altering_cdata
    block = parser.parse("<p>A<span>&nbsp;</span>B &amp;nbsp; &#160; <![CDATA[&nbsp;]]></p>").first

    assert_equal "A\u00a0B &nbsp; \u00a0 &nbsp;", block.text
  end

  def test_decodes_currency_and_symbol_references_only_once
    html = "<p>&yen;&euro;&pound;&cent;&copy;&reg; &amp;yen; <![CDATA[&yen;]]></p>"

    assert_equal "\u00a5\u20ac\u00a3\u00a2\u00a9\u00ae &yen; &yen;", parser.parse(html).first.text
  end

  def test_link_text_preserves_nested_faces_without_adding_a_url
    html = %(<p><a href="https://example.org" target="_blank"><b>A</b><br><i>B</i></a></p>)
    expected = parser.parse("<p><strong>A</strong><br><em>B</em></p>")

    assert_equal expected, parser.parse(html)
    assert_equal expected, parser.parse(html.sub("<a ", '<a style="text-decoration:none" '))
    assert_raises(Kumihan::Error) { parser.parse(html.sub("<a ", '<a style="text-decoration:underline" ')) }
  end

  def test_rejects_an_unsupported_named_character_reference_in_a_cell
    error = assert_raises(Kumihan::Error) { parser.parse("<table><tr><td>&unknown;</td></tr></table>") }

    assert_includes error.message, "Unsupported HTML character reference &unknown;"
  end

  def test_preserves_text_in_cell_headings_and_inline_formatting
    table = parser.parse(<<~HTML).first
      <table><tr><td>
        <h6><strong>Heading</strong></h6>
        <h4 class="label">Subheading</h4>
        A <strong>B<span class="suffix">C</span></strong><br><small><em>D</em></small>
        <h3>Closing</h3>
      </td></tr></table>
    HTML

    assert_equal "Heading\nSubheading\nA BC\nD\nClosing", table.rows.first.first.text.to_s
  end

  def test_normalizes_spaces_and_preserves_explicit_breaks_inside_nowrap
    block = parser.parse(<<~HTML).first
      <p> A  <span style="white-space: nowrap;">B <span>C</span><br>D E</span>  F </p>
    HTML

    assert_equal [["A", " ", "B C"], ["D E", " ", "F"]], block.text.lines
  end

  def test_still_rejects_unsupported_span_styles
    assert_raises(Kumihan::Error) { parser.parse('<p><span style="float: right">A</span></p>') }
  end

  def test_infers_a_header_within_tbody_without_changing_selector_ancestry
    html = <<~HTML
      <style>tbody > tr > th { font-size: 16pt }</style>
      <table><tbody><tr><th>A</th></tr><tr><td>B</td></tr></tbody></table>
    HTML
    table = parser.parse(html).first

    assert_equal 16, table.header.first.font_size
    assert_equal "B", table.rows.first.first.text
    assert table.repeat_header
  end

  def test_accepts_a_single_wrapped_table_row
    table = parser.parse("<table><div><tr><td>A</td></tr></div></table>").first
    assert_equal "A", table.rows.first.first.text
  end

  def test_mixed_rows_are_body_rows_with_individual_cell_defaults
    table = parser.parse("<table><tr><th>A</th><td>B</td></tr><tr><th>C</th><th>D</th></tr></table>").first
    assert_nil table.header
    first, second = table.rows
    assert_equal 2, second.size
    label, value = first
    assert_equal "center", label.align
    assert label.text_style[:bold]
    refute value.text_style[:bold]
  end

  def test_rejects_empty_headers_and_invalid_table_structure
    ["<thead></thead><tr><td>B</td></tr>", "<tr><th>A</th></tr>",
     "<tr><p>A</p></tr>", "<span><tr><td>A</td></tr></span>"].each do |body|
      assert_raises(Kumihan::Error) { parser.parse("<table>#{body}</table>") }
    end
  end

  def test_reads_a_table_header_and_body
    source = <<~HTML
      <table>
        <thead><tr><th>No.</th></tr></thead>
        <tbody><tr><td>123</td></tr></tbody>
      </table>
    HTML
    table = parser.parse(source).first

    assert_equal ["No."], table.header.map(&:text)
    assert_equal ["123"], table.rows.first.map(&:text)
  end

  def test_rejects_malformed_or_unsupported_markup
    ["<p>A<br></br></p>", "<p><%= code %></p>", "<!DOCTYPE html><p>A</p>", "<p style='color:red'>A</p>"].each do |input|
      assert_raises(Kumihan::Error) { parser.parse(input) }
    end
  end

  def test_normalizes_void_elements_without_rewriting_literal_text
    block = parser.parse(<<~HTML).first
      <p>A<!-- <br> --><br>B<br />C &lt;br&gt; <![CDATA[<br>]]></p>
    HTML

    assert_equal "A\nB\nC <br> <br>", block.text
  end

  def test_parses_supported_inline_styles
    block = parser.parse('<h2 style="font-size: 18pt; line-height: 25.5pt; TEXT-ALIGN: RIGHT;">Text</h2>').first

    assert_equal({ size: 18, line_height: 25.5, align: "right", bold: true, margin_top: 14.94, margin_bottom: 14.94 },
                 block.style)
  end

  def test_rejects_unsupported_css_and_invalid_values
    ["color: red", "font-size: 12em", "line-height: 0pt", "text-align: justify"].each do |style|
      assert_raises(Kumihan::Error) { parser.parse(%(<p style="#{style}">Text</p>)) }
    end
  end

  def test_combines_column_widths_from_header_and_body
    table = parser.parse(<<~HTML).first
      <table>
        <thead><tr><th style="width: 32pt">A</th><th>B</th></tr></thead>
        <tr><td>A</td><td style="width: 58pt">B</td></tr>
      </table>
    HTML

    assert_equal [32, 58], table.column_widths
  end

  def test_rejects_conflicting_column_widths
    source = <<~HTML
      <table>
        <tr><td style="width: 32pt">A</td></tr>
        <tr><td style="width: 40pt">B</td></tr>
      </table>
    HTML

    assert_raises(Kumihan::Error) { parser.parse(source) }
  end

  def test_applies_tag_class_source_order_and_inline_precedence
    blocks = parser.parse(<<~HTML)
      <style>
        .note { font-size: 18pt; text-align: center }
        p { font-size: 12pt; text-align: left; line-height: 28pt }
      </style>
      <p class="urgent note" style="text-align: right">Text</p>
      <style>.urgent { font-size: 20pt }</style>
    HTML

    assert_equal 1, blocks.length
    assert_equal({ size: 20, align: "right", line_height: 28, margin_top: 20, margin_bottom: 20 }, blocks.first.style)
  end

  def test_reads_stylesheet_with_multiline_comments
    block = parser.parse(<<~HTML).first
      <style>
        /* comment with { braces }
           and multiple lines */
        p /* selector comment */ { font-size: /* value comment */ 18pt }
      </style>
      <p>A</p>
    HTML

    assert_equal 18, block.style[:size]
  end

  def test_validates_row_alignment
    source = '<table><tr valign="TOP"><td>A</td></tr></table>'

    assert_equal "A", parser.parse(source).first.rows.first.first.text
    assert_raises(Kumihan::Error) { parser.parse(source.sub("TOP", "baseline")) }
  end

  def test_rejects_unsupported_stylesheet_syntax
    assert_raises(Kumihan::Error) { parser.parse("<style>div + p { width: 20pt }</style><p>A</p>") }
    assert_raises(Kumihan::Error) { parser.parse("<style>p { width: 20pt </style><p>A</p>") }
  end

  def test_rejects_stylesheet_properties_that_do_not_apply_to_cells
    source = "<style>td { margin: 4pt }</style><table><tr><td>A</td></tr></table>"

    assert_raises(Kumihan::Error) { parser.parse(source) }
  end

  def test_inline_auto_overrides_a_stylesheet_page_break
    block = parser.parse('<style>p { page-break-before: always }</style><p style="page-break-before: auto">A</p>').first

    assert_equal false, block.style[:page_break_before]
    assert_raises(Kumihan::Error) { parser.parse('<p style="page-break-before: left">A</p>') }
  end

  def test_inherits_text_properties_and_prefers_child_rules
    blocks = parser.parse(<<~HTML)
      <style>.parent { font-size: 18pt; line-height: 30pt; text-align: right } p { font-size: 12pt }</style>
      <div class="parent"><div><h1>Title</h1><p style="padding: 4pt">Text</p></div></div>
    HTML

    assert_equal({ size: 36, line_height: 30, align: "right", bold: true, margin_top: 24.12, margin_bottom: 24.12 },
                 blocks.first.style)
    assert_equal({ size: 12, line_height: 30, align: "right", padding: 4, margin_top: 12, margin_bottom: 12 },
                 blocks.last.style)
  end

  def test_does_not_inherit_width_or_padding
    blocks = parser.parse('<p style="width: 20pt; padding: 4pt">A</p><p>B</p>')

    assert_equal({ margin_top: 12, margin_bottom: 12 }, blocks.last.style)
    container = parser.parse('<div style="width: 20pt; padding: 4pt"><p>A</p></div>').first
    assert_equal({ width: 20, padding: 4 }, container.style)
    assert_equal blocks.last.style, container.children.first.style
  end

  def test_inherits_through_table_sections_and_overrides_on_cells
    table = parser.parse(<<~HTML).first
      <div style="font-size: 18pt; line-height: 30pt">
        <table><tbody style="text-align: right">
          <tr><td>A</td><td style="font-size: 12pt">B</td></tr>
        </tbody></table>
      </div>
    HTML

    assert_equal [18, 12], table.rows.first.map(&:font_size)
    assert_equal [30, 30], table.rows.first.map(&:line_height)
    assert_equal %w[right right], table.rows.first.map(&:align)
  end

  def test_cell_alignment_attribute_overrides_inheritance_but_not_css
    table = parser.parse(<<~HTML).first
      <style>.amount { text-align: right }</style>
      <table style="text-align: left">
        <thead><tr><th align="CENTER" colspan="3">Heading</th></tr></thead>
        <tr><td align="center">A</td><td align="center" class="amount">B</td>
          <td align="right" style="text-align: left">C</td></tr>
      </table>
    HTML

    assert_equal "center", table.header.first.align
    assert_equal %w[center right left], table.rows.first.map(&:align)
  end

  def test_rejects_invalid_table_width_attributes
    %w[0% 101% 10].each do |width|
      html = %(<table width="#{width}"><tr><td>A</td></tr></table>)
      assert_raises(Kumihan::Error) { parser.parse(html) }
    end
  end

  def test_rejects_unknown_cell_alignment_attribute
    assert_raises(Kumihan::Error) { parser.parse('<table><tr><td align="diagonal">A</td></tr></table>') }
  end

  def test_rejects_a_footer_without_body_rows_or_with_an_inconsistent_grid
    footer = "<tfoot><tr><td>A</td></tr></tfoot>"
    assert_raises(Kumihan::Error) { parser.parse("<table>#{footer}</table>") }
    assert_raises(Kumihan::Error) { parser.parse("<table><tr><td>A</td><td>B</td></tr>#{footer}</table>") }
  end

  def test_rejects_invalid_colspan_and_inconsistent_row_coverage
    assert_raises(Kumihan::Error) { parser.parse('<table><tr><td colspan="0">A</td></tr></table>') }
    source = '<table><tr><td colspan="2">A</td></tr><tr><td>B</td></tr></table>'
    assert_raises(Kumihan::Error) { parser.parse(source) }
  end

  private

  def merged_edges
    parser.parse(MERGED_TABLE).first.rows.flatten.map(&:edges)
  end

  def parser
    Kumihan::Html::Parser.new
  end
end
