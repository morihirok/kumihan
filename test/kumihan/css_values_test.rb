# frozen_string_literal: true

require "test_helper"

class KumihanCssValuesTest < Minitest::Test
  def test_long_word_can_use_free_space_but_not_cross_a_container_or_border
    html = '<p style="width:12pt">1231</p>'
    assert_equal 1, render(html).first.scan(" Tj").size
    assert_operator render(html, width: 15).first.scan(" Tj").size, :>, 1
    assert_operator render(html, x: 580).first.scan(" Tj").size, :>, 1
  end

  def test_explicit_wrapping_and_borders_prevent_word_overflow
    html = '<p style="width:12pt">1231</p>'
    ["overflow-wrap:anywhere", "word-break:break-all", "border:1pt solid"].each do |rule|
      assert_operator render(html.sub("12pt", "12pt;#{rule}")).first.scan(" Tj").size, :>, 1
    end
  end

  def test_inline_size_does_not_enable_unimplemented_styles
    assert_raises(Kumihan::Error) { render('<p><strong style="color:#333">1</strong></p>') }
  end

  def test_table_fragments_account_for_large_inline_text
    html = '<table><tr><td style="padding:0">1<br><b style="font-size:20pt">2</b><br>3</td></tr></table>'
    pages = render(html, page_height: 80, page_margin_top: 20, page_margin_bottom: 20)

    assert_equal 2, pages.size
    assert_includes pages.first, "20 Tf 72 25.6 Td"
    assert_includes pages.last, "12 Tf 72 48 Td"
  end

  def test_nested_inline_sizes_share_a_baseline_and_expand_only_their_line
    html = "<style>strong { font-size: 20pt }</style>" \
           '<p style="margin:0">1<strong>2<span style="font-size:75%">3</span></strong><br>1</p>'
    page = render(html).first

    assert_match(/12 Tf 72 700 Td/, page)
    assert_match(/20 Tf [\d.]+ 700 Td/, page)
    assert_match(/15 Tf [\d.]+ 700 Td/, page)
    assert_includes page, "12 Tf 72 684 Td"
  end

  def test_explicit_small_size_overrides_default_and_affects_page_breaks
    html = '<p style="margin:0">1<br><small style="font-size:20pt">2</small><br>3</p>'
    pages = render(html, page_height: 80, page_margin_top: 20, page_margin_bottom: 20)

    assert_equal 2, pages.size
    assert_includes pages.first, "20 Tf 72 25.6 Td"
    assert_includes pages.last, "12 Tf 72 48 Td"
  end

  def test_percentage_margins_use_parent_content_width_on_both_axes
    html = '<div style="width: 120pt"><p style="margin: 5% 0% 10% 15%">1</p><p>2</p></div>'
    expected = html.sub("5% 0% 10% 15%", "6pt 0 12pt 18pt")

    assert_equal render(expected), render(html)
  end

  def test_css_borders_snap_to_whole_pixels_after_zoom
    css = Kumihan::Css::Declarations.new(zoom: 2)
    style = css.parse("border: 1pt solid; border-top: 0.1px solid; border-right: 0pt solid; padding: 1pt")

    assert_equal 1.5, style[:border_left].first
    assert_equal 0.75, style[:border_top].first
    assert_equal 0, style[:border_right].first
    assert_equal 2, style[:padding_left]
  end

  def test_zoom_scales_absolute_sizes_once_and_preserves_relative_dimensions
    html = <<~HTML
      <style>p { width: 50%; font-size: 10pt; padding: 2px; line-height: 1.5 }</style>
      <p style="border: 1pt solid">1<br>2</p>
      <table style="width: 90pt"><tr><td style="font-size: 50%">3</td></tr></table>
    HTML
    scaled = <<~HTML
      <p style="width: 100pt; font-size: 20pt; padding: 3pt; line-height: 30pt; border: 2pt solid">1<br>2</p>
      <table style="width: 180pt"><tr><td style="padding: 8pt; font-size: 12pt">3</td></tr></table>
    HTML

    assert_equal render(scaled, size: 24, width: 200), render(html, zoom: 2, width: 200)
  end

  def test_zoom_reflows_text_without_scaling_page_margins
    html = '<p style="margin: 0">1<br>2<br>3</p>'
    options = { page_height: 100, page_margin_top: 20, page_margin_bottom: 20 }

    assert_equal 1, render(html, **options).size
    pages = render(html, zoom: 2, **options)
    assert_equal 2, pages.size
    pages.each { |page| assert_includes page, "24 Tf 72 56 Td" }
  end

  def test_invalid_zoom
    [0, -1, nil, Float::INFINITY, Float::NAN, "large"].each do |zoom|
      assert_raises(Kumihan::Error) { render("<p>1</p>", zoom:) }
    end
  end

  def test_absolute_units_resolve_before_layout
    html = %(<p style="width: 1in; margin: 2.54cm; padding: 2.54mm">1</p>)
    points = %(<p style="width: 72pt; margin: 72pt; padding: 7.2pt">1</p>)

    assert_equal render(points), render(html)
  end

  def test_nested_percent_font_sizes_and_inherited_unitless_line_height
    html = '<div style="font-size: 150%; line-height: 1.4"><p style="font-size: 50%">1<br>2</p></div>'
    page = render(html, size: 20).first

    assert_includes page, "15 Tf 72 690 Td"
    assert_includes page, "15 Tf 72 669 Td"
  end

  def test_percentage_width_and_auto_margins_center_the_outer_box
    html = '<p style="width: 50%; margin: 0 auto; padding: 2pt 5pt; border: solid 1pt #ccc">1</p>'
    page = render(html, width: 200).first

    assert_includes page, "122 705.25 Td"
    assert_includes page, "0.8 0.8 0.8 RG"
    assert_includes page, "116.62 700.48 110.75 19.15 re"
  end

  def test_shorthand_order_and_important_sides
    html = <<~HTML
      <style>p { padding-left: 8pt !important; margin-bottom: 30pt }</style>
      <p style="margin: 4px 0 2pt; padding: 1pt 2pt 3pt 4pt">1</p><p>2</p>
    HTML
    page = render(html).first

    assert_includes page, "80 704 Td"
    assert_includes page, "80 674.6 Td"
  end

  def test_border_shorthands_are_equivalent
    expected = render('<p style="border: 1px solid #ccc">1</p>')

    assert_equal expected, render('<p style="border: #ccc solid 1px">1</p>')
    assert_equal render("<p>1</p>"), render('<p style="border: 0">1</p>')
  end

  def test_splits_a_paragraph_with_asymmetric_insets_and_border
    html = '<h3 style="margin: 0; font-size: 12pt; line-height: 20pt; ' \
           'padding: 1pt 2pt 3pt 4pt; border-bottom: 2pt solid #f00">1<br>2</h3>'
    pages = render(html, width: 60, page_height: 80, page_margin_top: 20, page_margin_bottom: 15)

    assert_equal 2, pages.size
    pages.each do |page|
      assert_includes page, "76 47 Td"
      assert_includes page, "1 0 0 rg 72 34.5 60 1.5 re f"
    end
  end

  def relative_width_table
    <<~HTML
      <table style="width: 80%; line-height: 1.5"><tr style="border-top: 3px double #ccc">
        <td style="width: 62.5%; padding: 2pt 4pt; font-size: 150%">1<br>2</td>
        <td style="border: 0; padding: 0">3</td></tr></table>
    HTML
  end

  def test_row_border_and_relative_cell_widths
    page = render(relative_width_table, width: 200).first

    assert_equal 2, page.scan("0.8 0.8 0.8 rg").size
    assert_includes page, "18 Tf 76 697.75 Td"
    assert_includes page, "18 Tf 76 670.75 Td"
    assert_includes page, "12 Tf 180 708 Td"
    legacy = relative_width_table.sub("width: 62.5%", "width: 62.5%; box-sizing: border-box")
    assert_includes render(legacy, width: 200).first, "12 Tf 172 708 Td"
  end

  def test_invalid_lengths_do_not_produce_invalid_geometry
    ["margin: 1pt 2pt 3pt 4pt 5pt", "padding: 0 auto", "width: 0%", "line-height: 0",
     "border: 1pt solid double", "width: 20pt; margin-right: 600pt"].each do |css|
      assert_raises(Kumihan::Error) { render(%(<p style="#{css}">1</p>)) }
    end
  end

  private

  def render(html, **)
    font_path = fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
    pdf_page_contents(Kumihan.render(html, font_path:, **))
  end
end
