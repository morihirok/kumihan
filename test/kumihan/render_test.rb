# frozen_string_literal: true

require "test_helper"

class KumihanRenderTest < Minitest::Test
  def test_single_right_float_reserves_its_line
    html = '<div><span style="float:right">書</span></div><p>請</p>'
    pdf = Kumihan.render(html, font_path:, css: "body,p {margin:0;line-height:18pt}",
                               y: 720, width: 100, html_defaults: :browser)
    assert_match(/160 708 Td .*72 690 Td/m, pdf_page_contents(pdf).first)
  end

  def test_absolute_date_after_inline_block_shares_its_line
    html = '<div style="position:relative"><h1 style="display:inline-block">請</h1>' \
           '<p style="position:absolute;right:0;display:inline-block">書</p></div><p>1</p>'
    css = "body,h1,p {margin:0;font-size:12pt;line-height:18pt}"
    pdf = Kumihan.render(html, font_path:, css:, y: 720, width: 100, html_defaults: :browser)
    page = pdf_page_contents(pdf).first
    assert_pdf_includes_all(page, ["72 708 Td", "160 708 Td", "72 690 Td"])
  end

  def test_browser_left_float_uses_the_smaller_of_maximum_and_remaining_width
    html = '<div><span style="float:left;max-width:36pt;background:#ccc">請求請求</span>' \
           '<span style="float:right">書</span></div><p>1</p>'
    options = { css: "body,p {margin:0;line-height:18pt}", font_path:, html_defaults: :browser, y: 720 }
    [[80, 36], [36, 24]].each do |width, limit|
      page = pdf_page_contents(Kumihan.render(html, width:, **options)).first
      assert_includes page, "72 684 #{limit} 36 re f"
      assert_includes page, "#{72 + width - 12} 708 Td"
      assert_includes page, "72 672 Td"
    end
    assert_raises(Kumihan::Error) { Kumihan.render(html, width: 10, **options) }
  end

  def test_browser_inline_column_shrinks_to_its_widest_child
    html = '<div><div style="display:inline-block;background:#ccc"><p>請求</p><p>書</p></div>' \
           '<div style="float:right;width:30pt"><p>1</p></div></div>'
    css = "body,p {margin:0;line-height:18pt}"
    pdf = Kumihan.render(html, css:, width: 80, font_path:, html_defaults: :browser, y: 720)
    page = pdf_page_contents(pdf).first
    assert_includes page, "72 684 24 36 re f"
    assert_includes page, "122 708 Td"
  end

  def test_underline_splits_at_wraps_and_stops_before_plain_text
    pdf = Kumihan.render("<p><u>1212</u>3</p>", font_path:, width: 14)
    page = pdf_page_contents(pdf).first
    assert_equal 2, page.scan(" re f").size
    assert_equal 3, page.scan(" Td ").size
  end

  def test_underline_keeps_bold_and_does_not_extend_to_the_next_run
    page = pdf_page_contents(Kumihan.render("<p><u><b>1</b></u>2</p>", font_path:)).first
    assert_includes page, "2 Tr"
    assert_equal 1, page.scan(" re f").size
    assert_equal 2, page.scan(" Td ").size
  end

  def test_empty_rule_and_empty_painted_box
    html = '<div style="border-bottom:2px solid #000;margin:10px 0"></div>' \
           '<div style="height:5pt;background:#ccc"></div>'
    pdf = Kumihan.render(html, css: "body {margin:0}", html_defaults: :browser, y: 720, font_path:)
    page = pdf_page_contents(pdf).first
    assert_includes page, "72 711 450 1.5 re f"
    assert_includes page, "72 698.5 450 5 re f"
  end

  def test_empty_rule_moves_to_next_page_intact
    html = '<div style="border-bottom:2px solid black"></div>'
    pages = pdf_page_contents(Kumihan.render(html, font_path:, y: 73))
    assert_equal 2, pages.size
    assert_includes pages.last, "72 768.39 450 1.5 re f"
  end

  def test_browser_final_cell_reserves_closing_padding_without_double_counting_short_lines
    html = "<div><table><tr><td><span>1<br/>2</span></td></tr></table></div>"
    css = "body {margin:0} table {border-spacing:0} td {padding:0} div {padding-bottom:6pt}" \
          "span {display:block; font-size:12pt; line-height:10pt; padding-bottom:5pt}"
    options = { font_path:, css:, html_defaults: :browser }
    assert_equal 1, pdf_page_contents(Kumihan.render(html, y: 103, **options)).size
    assert_equal 2, pdf_page_contents(Kumihan.render(html, y: 102, **options)).size
  end

  def test_overcommitted_percentages_reserve_the_final_word_width
    html = "<table><tr><td>1</td><td>22 33</td></tr></table>"
    css = "body {margin:0} table {width:100%;border-spacing:0} td {width:40%;padding:0} td:first-child {width:96%}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, y: 720, width: 160)
    assert_match(/([\d.]+) 708 Td <00020002>.*\1 690 Td <00030003>/m, pdf_page_contents(pdf).first)
  end

  def test_browser_inline_cell_preserves_parent_line_height
    html = "<table><tr><td><span>1<div></div><span>2</span></span></td></tr></table><p>3</p>"
    css = "body,p {margin:0} table {border-spacing:0} td {line-height:24pt;padding:0} span {line-height:14pt}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, y: 720)
    assert_match(/72 660 Td <0003>/, pdf_page_contents(pdf).first)
  end

  def test_browser_span_lines_and_empty_vertical_margin
    html = "<div><span>1</span><br/><span>2</span><div></div><span>3</span></div>"
    css = "body {margin:0} span {line-height:22pt} div div {margin-top:5pt}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, y: 720)
    assert_match(/72 708 Td .*72 686 Td .*72 659 Td/m, pdf_page_contents(pdf).first)
  end

  def test_empty_browser_breaks_separate_content_without_blank_pages
    marker = '<div style="page-break-before:always"></div>'
    html = [marker, "<p>1</p>", marker, marker, "<p>2</p>", marker].join
    pages = pdf_page_contents(Kumihan.render(html, font_path:, html_defaults: :browser))
    assert_equal 2, pages.size
    assert_includes pages.last, "<0002>"
  end

  def test_browser_separate_table_padding_surrounds_its_rows
    html = "<table><tr><td>1</td></tr></table><p>2</p>"
    css = "body, p {margin:0} table {padding:6pt 0 8pt; border-spacing:0} td {padding:0; line-height:20pt}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, y: 720)
    assert_match(/72 702 Td .*72 674 Td/m, pdf_page_contents(pdf).first)
  end

  def test_browser_sibling_columns_reserve_height_and_background
    html = '<div class="a"><p>1</p></div><div class="b"><p>2</p></div><p>3</p>'
    css = "body,p {margin:0} div {width:50%;height:60pt;background:#ccc} .a {float:left} .b {float:right}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, y: 720, width: 200)
    page = pdf_page_contents(pdf).first
    assert_includes page, "72 660 100 60 re f"
    assert_includes page, "172 660 100 60 re f"
    assert_match(/72 648 Td <0003>/, page)
  end

  def test_both_left_columns_paint_in_the_browser_float_layer
    html = "<p>1</p><div><div>2</div><div>3</div></div><p>1</p>"
    css = "div > div {float:left; width:50%}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser)
    assert_equal %w[0002 0003 0001 0001], pdf_page_contents(pdf).first.scan(/<(\w+)> Tj/).flatten
  end

  def test_browser_viewport_width_uses_print_area_not_parent_width
    html = '<div style="width:150pt"><div style="max-width:50vw;margin:auto">1</div></div>'
    pdf = Kumihan.render(html, css: "body {margin:0}", font_path:, html_defaults: :browser, width: 200)
    assert_match(/97 [\d.]+ Td/, pdf_page_contents(pdf).first)
  end

  def test_browser_percentage_column_takes_precedence_over_absolute_maximum
    html = "<table><tr><td>1</td><td>2</td></tr></table>"
    css = "body {margin:0} table {width:100%;border-spacing:0} td {width:50%;max-width:20vw;padding:0}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, width: 200)
    assert_match(/172 [\d.]+ Td/, pdf_page_contents(pdf).first)
  end

  def test_browser_distributes_percentage_columns_over_the_specified_table_width
    html = '<table style="width:100%"><tr><td>1</td><td>2</td></tr></table>'
    css = "body {margin:0} table {border-spacing:0} td {padding:0; width:25%} td:first-child {width:50%}"
    options = { font_path:, html_defaults: :browser, width: 150 }
    pdf = Kumihan.render(html, css:, **options)
    assert_match(/172 [\d.]+ Td/, pdf_page_contents(pdf).first)
    pdf = Kumihan.render(html, css: css.sub("25%", "75%"), **options)
    assert_match(/132 [\d.]+ Td/, pdf_page_contents(pdf).first)
  end

  def test_browser_pairs_two_left_columns_and_clears_the_taller_side
    html = '<div style="overflow:auto"><div>1<br>2</div><div>3</div></div><p>1</p>'
    css = "body,p {margin:0} div > div {float:left; width:40%}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, width: 200)
    lines = pdf_page_contents(pdf).first.scan(/([\d.]+) ([\d.]+) Td/).map { |pair| pair.map(&:to_f) }
    assert_equal [72, 72, 152, 72], lines.map(&:first)
    first, second, third, last = lines.map(&:last)
    assert_equal first, third
    assert_operator last, :<, second
  end

  def test_browser_cell_keeps_heading_metrics_separate_from_following_text
    html = "<table><tr><td><h3>1</h3><address>2</address></td></tr><tr><td>3</td></tr></table>"
    css = "body {margin:0} table {border-spacing:0} td {line-height:16pt; padding:0}" \
          "h3 {font-size:18pt; line-height:24pt; margin:3pt 0 5pt}"
    pdf = Kumihan.render(html, font_path:, css:, html_defaults: :browser, y: 720)
    lines = pdf_page_contents(pdf).first.scan(/(\d+) Tf [\d.]+ ([\d.]+) Td/).map { |pair| pair.map(&:to_f) }
    assert_equal [18, 12, 12], lines.map(&:first)
    assert_in_delta 660, lines[2].last
  end

  def test_browser_container_padding_does_not_repeat_at_page_boundaries
    html = "<div><table>#{"<tr><td>1</td></tr>" * 6}</table></div>"
    css = "body {margin:0; padding:5pt} div {padding:5pt} table {border-spacing:0} td {padding:0; line-height:20pt}"
    options = { font_path:, page_height: 100, page_margin_top: 20, page_margin_bottom: 20, y: 80 }
    pages = pdf_page_contents(Kumihan.render(html, css:, html_defaults: :browser, **options))
    assert_equal([2, 3, 1], pages.map { |page| page.scan(" Tj").size })
    assert_match(/82 5\d[.\d]* Td/, pages.first)
    assert_match(/82 6\d[.\d]* Td/, pages[1])
  end

  def test_nested_table_keeps_rows_in_order_inside_the_outer_cell
    html = <<~HTML
      <table><tr><td colspan="2">
        <table><thead><tr><th>1</th><th>2</th></tr></thead>
          <tr><td>3</td><td>1</td></tr></table>
      </td></tr><tr><td>2</td><td>3</td></tr></table>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, html_defaults: :browser)).first
    assert_equal %w[0001 0002 0003 0001 0002 0003], page.scan(/<(\w+)> Tj/).flatten
    assert_equal 3, page.scan(/ ([\d.]+) Td/).flatten.uniq.size
    assert_raises(Kumihan::Error) { Kumihan.render(html.sub("<table><thead>", "7<table><thead>"), font_path:) }
  end

  def test_nested_table_too_tall_for_a_page_reports_a_layout_error
    inner = "<table>#{"<tr><td>1</td></tr>" * 12}</table>"
    html = "<table><tr><td>#{inner}</td></tr></table>"
    error = assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, page_height: 220, y: 148) }
    assert_match(/nested table/i, error.message)
  end

  def test_nested_table_moves_with_its_parent_row
    inner = "<table><tr><td>2</td></tr><tr><td>3</td></tr></table>"
    html = "<table><tr><td>1</td></tr><tr><td>#{inner}</td></tr></table>"
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 220, y: 130))
    assert_equal([%w[0001], %w[0002 0003]], pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
    assert_raises(Kumihan::Error) { Kumihan.render(html.sub("<table><tr><td>2", '<table style="width:500pt"><tr><td>2'), font_path:) }
  end

  def test_browser_caps_div_width_before_distributing_auto_margins
    options = { font_path:, width: 200, html_defaults: :browser }
    html = "<div><p>1</p></div>"
    css = "body {margin:0} div {padding:10pt; margin:auto; max-width:50%}"
    page = pdf_page_contents(Kumihan.render(html, **options, css:)).first
    assert_match(/ 122 [\d.]+ Td/, page)
    boxed = "#{css} div {width:100%; box-sizing:border-box}"
    assert_match(/ 132 [\d.]+ Td/, pdf_page_contents(Kumihan.render(html, **options, css: boxed)).first)
  end

  def test_default_cell_border_keeps_sides_but_not_internal_horizontal_rules
    html = "<table><tr><td>1<br>2<br>3<br>1<br>2<br>3<br>1</td></tr></table>"
    options = { font_path: font_path, page_height: 100, page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal([3, 2, 3], pages.map { |page| page.scan(" re f").size })
    unruled = Kumihan.render(html, **options, css: "td {border:none}")
    refute_includes pdf_page_contents(unruled).join, " re f"
  end

  def test_row_breaks_share_one_boundary_and_repeat_table_sections
    html = <<~HTML
      <table><thead><tr><th>1</th></tr></thead>
        <tr style="page-break-after:always"><td>2</td></tr>
        <tr style="page-break-before:always"><td>3</td></tr>
        <tfoot><tr><td>書</td></tr></tfoot></table>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:))
    assert_equal([%w[0001 0002 0003], %w[0001 0004 0003]], pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
  end

  def test_explicit_row_break_splits_a_connected_group_without_repeating_the_label
    html = <<~HTML
      <table><tr><td rowspan="2">1</td><td>2</td></tr>
        <tr style="page-break-before:always"><td>3</td></tr></table>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:))
    assert_equal([%w[0001 0002], %w[0003]], pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
  end

  def test_multirow_footer_repeats_as_one_group
    html = <<~HTML
      <table><tr><td>1</td></tr><tr><td>1</td></tr>
        <tfoot><tr><td>2</td></tr><tr><td>3</td></tr></tfoot></table>
    HTML
    options = { font_path: font_path, page_height: 120, page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal(Array.new(2, %w[0001 0002 0003]), pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
    assert_raises(Kumihan::Error) { Kumihan.render(html, **options, page_height: 100) }
  end

  def test_footer_repeats_with_the_header_unless_in_normal_flow
    html = <<~HTML
      <table><thead><tr><th>1</th></tr></thead>
        <tr><td>2</td></tr><tr><td>2</td></tr><tr><td>2</td></tr>
        <tfoot><tr><td>3</td></tr></tfoot></table>
    HTML
    options = { font_path: font_path, page_height: 120, page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal(Array.new(3, %w[0001 0002 0003]), pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
    once = Kumihan.render(html, **options, css: "tfoot {display:table-row-group}")
    assert_equal 1, pdf_page_contents(once).join.scan("<0003> Tj").size
  end

  def test_partial_css_column_width_is_content_width_on_a_sized_table
    html = <<~HTML
      <table style="width:200pt"><tr>
        <td style="width:25%;padding:4pt;border:1pt solid">1</td><td>2</td></tr></table>
    HTML
    outer = html.sub("width:25%", "width:59.5pt;box-sizing:border-box")
    assert_equal pdf_page_contents(Kumihan.render(outer, font_path:)),
                 pdf_page_contents(Kumihan.render(html, font_path:))
  end

  def test_cell_box_sizing_accounts_for_asymmetric_padding_and_borders
    html = <<~HTML
      <table><tr><td style="box-sizing:content-box;width:25%;height:24pt;
        padding:2pt 3pt 4pt 5pt;border-left:1.5pt solid">1</td><td>2</td></tr></table>
    HTML
    outer = html.sub("content-box", "border-box").sub("25%", "59.5pt").sub("24pt", "30pt")
    assert_equal pdf_page_contents(Kumihan.render(outer, width: 200, font_path:)),
                 pdf_page_contents(Kumihan.render(html, width: 200, font_path:))
  end

  def test_content_width_uses_resolved_collapsed_edges
    html = <<~HTML
      <table style="border-collapse:collapse"><tr>
        <td style="box-sizing:content-box;width:50pt;padding:0">1</td>
        <td style="border-left:3pt solid">2</td></tr></table>
    HTML
    outer = html.sub("box-sizing:content-box;width:50pt", "width:51.5pt")
    assert_equal pdf_page_contents(Kumihan.render(outer, font_path:)),
                 pdf_page_contents(Kumihan.render(html, font_path:))
  end

  def test_spanning_width_reserves_only_the_unassigned_part_of_a_group
    html = <<~HTML
      <table style="border-spacing:2pt">
        <tr><td colspan="2" style="width:90pt">1</td><td>2</td></tr>
        <tr><td style="width:30pt">1</td><td>2</td><td>3</td></tr>
      </table>
    HTML
    expected = html.sub(' style="width:90pt"', "").sub("<td>2</td><td>3", '<td style="width:58pt">2</td><td>3')
    assert_equal pdf_page_contents(Kumihan.render(expected, font_path:)),
                 pdf_page_contents(Kumihan.render(html, font_path:))
  end

  def test_later_span_does_not_shrink_a_column_with_the_same_width
    html = <<~HTML
      <table><tr><td style="width:30%">1</td><td>2</td><td>3</td></tr>
        <tr><td colspan="2" style="width:30%">1</td><td>2</td></tr></table>
    HTML
    expected = html.sub('colspan="2" style="width:30%"', 'colspan="2"')
    assert_equal pdf_page_contents(Kumihan.render(expected, font_path:)),
                 pdf_page_contents(Kumihan.render(html, font_path:))
  end

  def joined_table
    <<~HTML
      <table><tr><td colspan="3">1</td></tr>
      <tr><td rowspan="2" colspan="2" valign="bottom">2</td><td>3</td></tr>
      <tr><td>書</td></tr></table>
    HTML
  end

  def test_joined_rows_move_as_a_unit_without_repeating_content
    html = joined_table
    options = { font_path: font_path, page_height: 100, page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal([%w[0001], %w[0002 0003 0004]], pages.map { |page| page.scan(/<(\w+)> Tj/).flatten })
    assert_includes pages.last, "300 44.8 re"
  end

  def test_joined_rows_split_when_too_tall_for_a_fresh_page
    options = { font_path: font_path, page_margin_top: 25, page_margin_bottom: 25 }
    split = pdf_page_contents(Kumihan.render(joined_table, **options, page_height: 90))
    assert_equal([%w[0001], %w[0002 0003], %w[0004]], split.map { |page| page.scan(/<(\w+)> Tj/).flatten })
  end

  def test_merged_text_taller_than_several_pages
    lines = Array.new(25, "1").join("<br>")
    html = %(<table><tr><td rowspan="2">#{lines}</td><td>2</td></tr><tr><td>3</td></tr></table>)
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 130,
                                                   page_margin_top: 25, page_margin_bottom: 25))
    assert_operator pages.size, :>=, 5
    assert_equal({ "0001" => 25, "0002" => 1, "0003" => 1 }, pages.join.scan(/<(\w+)> Tj/).flatten.tally)
  end

  def test_single_header_only_reserves_space_on_the_first_fragment
    html = <<~HTML
      <table><thead style="display:table-row-group"><tr><th>1</th><th>1</th></tr></thead>
        <tr><td rowspan="5">2</td><td>3</td></tr>
        <tr><td>3</td></tr><tr><td>3</td></tr><tr><td>3</td></tr><tr><td>3</td></tr></table>
    HTML
    options = { font_path: font_path, page_height: 120, page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal([2, 3], pages.map { |page| page.scan("<0003> Tj").size })
    moved = pdf_page_contents(Kumihan.render(html, **options, y: 45))
    assert_equal([0, 2, 3], moved.map { |page| page.scan("<0003> Tj").size })
  end

  def test_oversized_joined_rows_split_the_cell_text_only_at_line_boundaries
    html = <<~HTML
      <table><tr><td rowspan="4">1<br>2<br>3<br>1<br>2<br>3</td><td>書</td></tr>
        <tr><td>書</td></tr><tr><td>書</td></tr><tr><td>書</td></tr></table>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 102,
                                                   page_margin_top: 25, page_margin_bottom: 25))
    assert_equal 2, pages.size
    assert_equal %w[0001 0002 0003 0004 0004], pages.first.scan(/<(\w+)> Tj/).flatten
    assert_equal %w[0001 0002 0003 0004 0004], pages.last.scan(/<(\w+)> Tj/).flatten
  end

  def test_overlapping_row_groups_keep_neighboring_cells_once
    html = <<~HTML
      <table><tr><td rowspan="2">1</td><td>2</td></tr>
        <tr><td rowspan="2">3</td></tr><tr><td>書</td></tr></table>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 80,
                                                   page_margin_top: 25, page_margin_bottom: 25))
    assert_equal 2, pages.size
    assert_equal %w[0001 0002 0003 0004], pages.join.scan(/<(\w+)> Tj/).flatten
  end

  def test_multiple_header_rows_repeat_together
    html = <<~HTML
      <table><thead><tr><th>1</th></tr><tr><td>2</td></tr></thead>
      <tbody><tr><td>3</td></tr><tr><td>書</td></tr></tbody></table>
    HTML
    pdf = Kumihan.render(html, font_path:, page_height: 120, page_margin_top: 25, page_margin_bottom: 25)
    pages = pdf_page_contents(pdf).map { |page| page.scan(/<(\w+)> Tj/).flatten }
    assert_equal [%w[0001 0002 0003], %w[0001 0002 0004]], pages
  end

  def test_browser_cells_use_natural_line_spacing_and_center_shorter_cells
    html = "<table><tr><td>1<br>2</td><td>3</td></tr></table>"
    css = "body {margin:0} table {border-spacing:0} td {padding:0; width:50pt}"
    pdf = Kumihan.render(html, font_path:, css:, html_defaults: :browser, y: 720)
    assert_pdf_includes_all(pdf_page_contents(pdf).first, ["72 708 Td", "72 690 Td", "122 699 Td"])
  end

  def test_browser_paints_floated_spans_above_backgrounds_before_normal_text
    html = <<~HTML
      <p>1</p>
      <p style="background:#eee"><span style="float:right"><strong>2</strong></span>3</p>
      <p><span style="float:right">書</span>請</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, html_defaults: :browser)).first
    assert_match(/re f.*2 Tr.*Tj ET\nQ/m, page)
    assert_equal %w[0003 0005 0001 0002 0004], page.scan(/<(\w+)> Tj/).flatten
  end

  def test_separate_spacing_reserves_outer_gaps_and_keeps_footer_in_flow
    html = <<~HTML
      <style>table {border-collapse:separate; border-spacing:4pt 6pt; margin-bottom:10pt}
      tr {page-break-inside:avoid} td {padding:0; line-height:1} tfoot {display:table-row-group}</style>
      <table><tr><td>1</td><td>2</td></tr><tfoot><tr><td colspan="2">3</td></tr></tfoot></table>
      <p style="margin:0">1</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 100)).first
    assert_pdf_includes_all(page, ["76 702 Td", "124 702 Td", "76 684 Td", "72 656 Td"])
    refute_includes page, "re S"
  end

  def test_separate_spacing_repeats_at_page_boundaries
    html = '<table style="border-spacing:4pt"><tr><td>1</td></tr><tr><td>2</td></tr></table>'
    css = "td {padding:0; line-height:1}"
    pdf = Kumihan.render(html, font_path:, css:, page_height: 175)
    pages = pdf_page_contents(pdf)
    assert_equal 2, pages.size
    pages.each { |page| assert_includes page, "76 87 Td" }
  end

  def test_relative_container_without_displacement_keeps_normal_flow
    html = "<div><p>1</p></div>"
    expected = Kumihan.render(html, font_path:)
    css = "div { position:relative; top:0; right:0px }"
    assert_equal expected, Kumihan.render(html, font_path:, css:)
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, css: "div { position:relative; top:1pt }") }
  end

  def test_browser_defaults_give_fragments_a_body_and_natural_paragraph_spacing
    html = "<p>1<br>2</p>"
    pdf = Kumihan.render(html, font_path:, html_defaults: :browser)
    page = pdf_page_contents(pdf).first
    assert_includes page, "78 751.89 Td"
    assert_includes page, "78 733.89 Td"
    assert_equal pdf, Kumihan.render("<body>#{html}</body>", font_path:, html_defaults: :browser)
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, html_defaults: :unknown) }
  end

  def test_explicit_body_and_line_height_override_browser_defaults
    css = "body { margin:0; line-height:15pt }"
    pdf = Kumihan.render("<p>1<br>2</p>", font_path:, css:, html_defaults: :browser)
    assert_includes pdf_page_contents(pdf).first, "72 742.89 Td"
  end

  def test_right_aligned_span_shares_a_padded_paragraph_with_styled_text
    html = <<~HTML
      <p style="margin:0; padding:4pt"><span style="float:right">書</span><strong>請</strong></p>
      <p style="margin:0">1</p>
    HTML
    css = "* { margin: 0; padding: 0 }"
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 100, css:)).first
    assert_includes page, "2 Tr /F1 12 Tf 76 704 Td"
    assert_includes page, "156 704 Td"
    assert_includes page, "72 685.6 Td"
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, width: 30) }
  end

  def test_loose_text_uses_font_line_metrics_unless_line_height_is_set
    html = "<div>1<br></div><div>2</div>"
    page = pdf_page_contents(Kumihan.render(html, font_path:)).first
    assert_includes page, "72 690 Td"
    page = pdf_page_contents(Kumihan.render(html, font_path:, css: "div { line-height: 15pt }")).first
    assert_includes page, "72 693 Td"
  end

  def test_draws_horizontal_rule_between_blocks
    html = '<div><p>1</p><hr style="margin:0"><p>2</p></div>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, css: "p {margin:0}", width: 90)).first
    assert_match(/<0001> Tj.*72 704\.85 90 0\.75 re f.*<0002> Tj/m, page)
  end

  def test_centers_div_and_restores_outer_flow
    html = <<~HTML
      <div style="width: 50%; margin: 0 auto; padding: 4pt; border: 1pt solid; background-color: #eeeeee">
        <p>1</p><p>2</p>
      </div>
      <p>3</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 200)).first
    assert_match(/re f.*re S.*122 691\.25 Td.*122 664\.85 Td.*72 621\.7 Td/m, page)
  end

  def test_repeats_nested_div_insets_across_pages
    html = '<div style="padding: 5pt; background-color: #eeeeee"><div style="padding: 2pt">1<p>2</p></div></div>'
    pdf = Kumihan.render(html, font_path:, page_height: 180)
    pages = pdf_page_contents(pdf)
    assert_equal 2, pages.size
    pages.each { |page| assert_match(/re f.*79 89 Td/m, page) }
  end

  def test_rejects_overflowing_div_or_child
    ['<div style="width: 100%; padding: 1pt">1</div>',
     '<div style="width: 30pt"><p style="width: 40pt">1</p></div>',
     '<div style="padding-top: 900pt">1</div>'].each do |html|
      assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    end
  end

  def test_renders_html_fragment_to_binary_pdf
    pdf = Kumihan.render("<p>\u8acb\u6c42\u66f8</p>", font_path:)

    assert_equal Encoding::BINARY, pdf.encoding
    assert_pdf_document(pdf)
    assert_includes pdf_page_contents(pdf).first, "<000100020003> Tj"
  end

  def test_renders_complete_document_with_head_styles_and_custom_page
    pdf = Kumihan.render(document, font_path:, page_width: 220, page_height: 500, page_margin_top: 20, x: 20)

    assert_includes pdf, "/MediaBox [0 0 220 500]"
    assert_includes pdf_page_contents(pdf).first, "/F1 18 Tf 20 444 Td"
  end

  def test_rejects_y_outside_the_page_or_not_finite
    [900, -1, Float::INFINITY, Float::NAN].each do |y|
      error = assert_raises(Kumihan::Error) { Kumihan.render("<p>1</p>", font_path:, y:) }
      assert_match(/HTML y.*page height/, error.message)
    end
  end

  def test_rejects_x_outside_the_page_or_not_numeric
    [-1, 600, "left"].each do |x|
      error = assert_raises(Kumihan::Error) { Kumihan.render("<p>1</p>", font_path:, x:) }
      assert_match(/HTML x.*page width/, error.message)
    end
  end

  def test_allows_initial_position_on_the_page_edge
    pdf = Kumihan.render("<p>1</p>", font_path:, x: 0, y: 200, page_height: 200)

    assert_includes pdf_page_contents(pdf).first, "0 176 Td"
  end

  def test_rejects_text_that_does_not_fit_in_a_cell_at_the_page_edge
    html = %(<table><tr><td style="padding: 0">\u8acb</td></tr></table>)
    error = assert_raises(Kumihan::Error) do
      Kumihan.render(html, font_path:, page_width: 100, x: 90, width: 10, size: 24)
    end

    assert_includes error.message, "exceeds the cell content width"
  end

  def test_rejects_percentage_columns_that_exceed_the_table_width
    html = '<table width="50%"><tr><td width="60%">1</td><td width="60%">2</td></tr></table>'
    error = assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }

    assert_includes error.message, "Column widths exceed the available table width"
  end

  def test_cell_nowrap_preserves_breaks_and_uses_the_span_overflow_rule
    html = '<table><tr><td style="white-space:nowrap">123<br>2</td></tr></table>'
    span = '<table><tr><td><span style="white-space:nowrap">123<br>2</span></td></tr></table>'
    [20, 100].each do |width|
      assert_equal pdf_page_contents(Kumihan.render(span, font_path:, width:)),
                   pdf_page_contents(Kumihan.render(html, font_path:, width:))
    end
  end

  def test_wraps_a_nowrap_span_wider_than_its_cell
    html = '<table><tr><td><span style="white-space: nowrap">123</span></td></tr></table>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 20)).first

    assert_equal "000100020003", page.scan(/<(\w+)> Tj/).join
    assert_operator page.scan(" Tj").size, :>, 1
  end

  def test_implicit_table_header_repeats_like_an_explicit_header
    header = "<tr><th>1</th></tr>"
    rows = "<tr><td>2</td></tr><tr><td>3</td></tr>"
    options = { font_path: font_path, page_height: 100, page_margin_top: 25, page_margin_bottom: 25 }
    explicit = Kumihan.render("<table><thead>#{header}</thead>#{rows}</table>", **options)
    implicit = Kumihan.render("<table>#{header}#{rows}</table>", **options)

    assert_equal 2, pdf_page_count(implicit)
    assert_equal explicit, implicit
  end

  def test_splits_long_rows_without_duplicating_short_cells
    lines = Array.new(120, "1").join("<br/>")
    html = "<table><thead><tr><th>2</th><th>2</th></tr></thead><tbody>" \
           "<tr><td>#{lines}</td><td>3</td></tr></tbody></table>"
    pages = pdf_page_contents(Kumihan.render(html, font_path:))

    assert_row_fragments(pages)
  end

  def assert_row_fragments(pages)
    assert_operator pages.size, :>, 1
    assert(pages.all? { |page| page.scan("<0001> Tj").size == 2 })
    assert_equal 120, pages.join.scan("<0002> Tj").size
    assert_equal 1, pages.join.scan("<0003> Tj").size
  end

  def test_cell_height_reserves_space_without_increasing_text_height
    html = <<~HTML
      <table><tr><td style="height:60pt">1</td>
      <td valign="middle">2</td><td valign="bottom">3</td></tr></table>
    HTML
    expected = pdf_page_contents(Kumihan.render(html, font_path:))
    actual = pdf_page_contents(Kumihan.render("<style>td {height:60pt}</style>#{html}", font_path:))

    assert_equal expected, actual
  end

  def test_css_vertical_align_overrides_cell_attribute
    html = '<table><tr><td>1<br>2</td><td valign="top" style="vertical-align: bottom">3</td></tr></table>'
    expected = html.sub('valign="top" style="vertical-align: bottom"', 'valign="bottom"')
    assert_equal pdf_page_contents(Kumihan.render(expected, font_path:)),
                 pdf_page_contents(Kumihan.render(html, font_path:))
  end

  def test_accepts_annotated_xhtml_and_styles_cell_paragraphs
    html = <<~HTML
      <!-- start --><html xmlns="http://www.w3.org/1999/xhtml"><body><h3>1</h3>
      <table><tr valign="middle"><td><p>1</p><p>2</p></td>
      <td style="font-weight: bold; color: #333">3</td></tr></table></body></html>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:)).first

    assert_includes page, "0.2 0.2 0.2 rg"
    assert_includes page, "BT 2 Tr /F1 12 Tf 301 651.87 Td"
    assert_includes page, "Tj ET\nQ"
  end

  def test_missing_glyph_policy_preserves_extracted_unicode
    html = "<p>1\u{1F384}</p>"
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    pdf = Kumihan.render(html, font_path:, missing_glyph: :notdef)

    assert_includes pdf, "<0002> <d83cdf84>"
  end

  def test_renders_optional_font_faces_and_small_text_on_one_baseline
    html = "<p>1<strong>2</strong><small><em>3</em></small></p>"
    pdf = Kumihan.render(html, font_path:, bold_font_path: font_path, italic_font_path: font_path)
    page = pdf_page_contents(pdf).first

    assert_includes pdf, "/F2 "
    assert_includes pdf, "/F3 "
    assert_match(%r{/F1 12 Tf 72 696 Td.*\nBT /F2 12 Tf \S+ 696 Td.*\nBT /F3 9\.6 Tf \S+ 696 Td}, page)
  end

  def test_rejects_external_doctype_and_erb
    assert_raises(Kumihan::Error) { Kumihan.render('<!DOCTYPE html SYSTEM "local"><html><body /></html>', font_path:) }
    assert_raises(Kumihan::Error) { Kumihan.render("<p><%= title %></p>", font_path:) }
  end

  def test_avoid_moves_group_to_next_page_only_if_it_fits
    html = '<style>p { margin: 0 }</style><p>1</p><div style="page-break-inside: avoid"><p>2</p><p>3</p></div>'
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 180))
    assert_equal([1, 2], pages.map { |page| page.scan(" Tj").size })

    tall = html.sub("</div>", "<p>1</p></div>")
    pages = pdf_page_contents(Kumihan.render(tall, font_path:, page_height: 180))
    assert_equal([2, 2], pages.map { |page| page.scan(" Tj").size })
  end

  def test_cell_height_is_a_minimum_and_table_can_move_together
    html = <<~HTML
      <p>1</p><table style="page-break-inside: avoid">
        <tr><td style="height: 30pt">2</td></tr>
        <tr><td style="height: 1pt">3</td></tr>
      </table>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 215))
    assert_equal 2, pages.size
    assert_includes pages.last, "76 127 Td"
    assert_includes pages.last, "76 89 Td"
  end

  def test_letter_spacing_affects_wrapping_and_is_scoped
    html = '<div style="letter-spacing: 4pt; overflow-wrap: anywhere"><p>請求</p></div><p>書</p>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 26)).first
    assert_equal 2, page.scan("4 Tc").size
    assert_equal 3, page.scan(" Tj").size
  end

  def test_inline_blocks_move_as_one_line_and_respect_margins
    html = <<~HTML
      <p>1</p>
      <div><h2 style="margin: 0; display: inline-block; width: 40pt">2</h2>
        <span style="margin-left: 5pt; border-bottom: 1pt solid">3</span></div>
    HTML
    pages = pdf_page_contents(Kumihan.render(html, font_path:, page_height: 180))
    assert_equal 2, pages.size
    assert_includes pages.last, "72 90 Td"
    assert_includes pages.last, "117 96 Td"
    assert_includes pages.last, "re f"
  end

  def test_places_float_pair_at_opposite_edges
    html = <<~HTML
      <style>.label { float: left } .value { float: right }</style>
      <div><span class="label">請</span><span class="value">書</span></div>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 100)).first
    assert_includes page, "72 708 Td"
    assert_includes page, "160 708 Td"
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, width: 20) }
  end

  def test_absolute_item_without_top_starts_below_the_first_child
    html = <<~HTML
      <div style="position: relative">
        <h1>請</h1><p style="position: absolute; right: 0">書</p>
      </div>
      <p>求</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 30, css: "h1, p { margin: 0 }")).first
    assert_includes page, "90 679.2 Td"
    assert_includes page, "72 664.8 Td"
  end

  def test_places_absolute_item_at_top_right_of_relative_group
    html = <<~HTML
      <div style="position: relative; width: 100pt">
        <h1>請</h1><p style="position: absolute; right: 0; top: 0">書</p>
      </div>
      <p>求</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, css: "h1, p { margin: 0 }")).first
    assert_includes page, "72 696 Td"
    assert_includes page, "160 708 Td"
    assert_includes page, "72 679.2 Td"
  end

  def test_top_only_box_styles_do_not_expand_to_other_edges
    html = '<div style="margin-top: 3pt; padding-top: 4pt; border-top: 1pt solid">1</div><p>2</p>'
    page = pdf_page_contents(Kumihan.render(html, font_path:)).first
    assert_includes page, "72 716.25 450 0.75 re f"
    assert_includes page, "72 700.25 Td"
    assert_includes page, "72 673.85 Td"
    refute_includes page, "re S"
  end

  def test_border_box_width_includes_padding_and_borders
    html = <<~HTML
      <div style="box-sizing: border-box; width: 100%; padding: 5pt; border: 1pt solid">
        <p style="box-sizing: border-box; width: 100%; padding: 2pt; text-align: right">書</p>
      </div>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 100)).first
    assert_includes page, "152.25 688.25 Td"
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, width: 10) }
  end

  def test_auto_width_reserves_padding_at_the_root_and_in_containers
    html = '<p style="padding: 6pt; text-align: right">書</p>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 100)).first
    assert_includes page, "154 690 Td"
    nested = Kumihan.render(%(<div style="width: 100pt">#{html}</div>), font_path:)
    assert_equal page, pdf_page_contents(nested).first
  end

  def test_header_cells_default_to_center_but_respect_explicit_alignment
    html = <<~HTML
      <table><tr><th>書</th><th style="text-align: left">請</th></tr>
        <tr><td>求</td><td>書</td></tr></table>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, width: 200)).first
    assert_includes page, "116 704 Td"
    assert_includes page, "176 704 Td"
    assert_includes page, "76 681.6 Td"
    inherited = html.sub("<table>", '<table style="text-align: right">')
    assert_includes pdf_page_contents(Kumihan.render(inherited, font_path:, width: 200)).first, "156 704 Td"
  end

  def test_reset_removes_all_implicit_spacing_and_bold
    html = "<h1>1</h1><p>2</p><p>3</p>"
    css = "h1, p { margin: 0; font-weight: normal; line-height: 1 }"
    page = pdf_page_contents(Kumihan.render(html, font_path:, css:)).first

    assert_includes page, "24 Tf 72 696 Td"
    assert_includes page, "12 Tf 72 684 Td"
    assert_includes page, "12 Tf 72 672 Td"
    refute_includes page, "2 Tr"
  end

  def test_only_the_larger_of_adjacent_block_margins_is_used
    html = '<p style="margin: 0 0 9pt">1</p><div style="margin-top: 4pt">2</div>'
    page = pdf_page_contents(Kumihan.render(html, font_path:)).first

    assert_includes page, "72 708 Td"
    assert_includes page, "72 684.6 Td"
  end

  def test_headings_and_header_cells_default_to_bold_but_can_be_overridden
    html = "<h2>1</h2><table><tr><th>2</th></tr><tr><td>3</td></tr></table>"
    page = pdf_page_contents(Kumihan.render(html, font_path:)).first
    assert_equal 2, page.scan("2 Tr").size

    css = "h2, th { font-weight: normal }"
    refute_includes pdf_page_contents(Kumihan.render(html, font_path:, css:)).first, "2 Tr"
  end

  private

  def document
    <<~HTML
      <!DOCTYPE html>
      <html lang="ja">
        <head><meta charset="UTF-8"><title>Report</title>
          <style type="text/css">p { font-size: 18pt }</style>
        </head>
        <body><p>\u8acb\u6c42<br>\u66f8</p></body>
      </html>
    HTML
  end

  def font_path
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end
end
