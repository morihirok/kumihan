# frozen_string_literal: true

require "test_helper"

class KumihanBrowserFlowTest < Minitest::Test
  def test_standalone_inline_div_shrinks_to_its_text
    page = render_pages('<div style="display:inline-block;border-bottom:2px solid #000">請求</div>').first
    assert_match(/24 1.5 re f/, page)
  end

  def test_inline_paragraph_in_standalone_and_paired_inline_columns
    column = '<div style="display:inline-block;width:60pt;background:#ccc">' \
             '<p style="display:inline-block;border-bottom:2px solid #000">請求</p></div>'
    right = '<div style="float:right">1</div>'
    [column, "<div>#{column}#{right}</div>", "<div>#{column}</div>"].each do |html|
      page = render_pages(html, css: "p {margin:0}").first
      assert_match(/60 19.5 re f/, page)
      assert_match(/24 1.5 re f/, page)
    end
  end

  def test_adjacent_inline_columns_fit_their_widest_paragraph
    column = '<div class="column"><p class="label">請</p><p>請求</p></div>'
    css = "body,p {margin:0;line-height:18pt} .column,.label {display:inline-block} .label {border-bottom:2px solid}"
    page = render_pages("<div>#{column}#{column}</div>", css:).first
    assert_equal 2, page.scan("12 1.5 re f").size
    assert_match(/96 [\d.]+ Td/, page)
  end

  def test_empty_blocks_share_one_margin_with_neighbors
    empty = '<div style="margin:30px 0"></div>'
    assert_equal 22.5, gap(empty)
    assert_equal 22.5, gap(empty * 3)
    assert_equal 22.5, gap(%(<div style="margin:5pt">#{empty}</div>))
    assert_equal 30, gap(%(<p style="margin-bottom:30pt">2</p>#{empty})) - 18
    assert_equal 22.5, gap('<p style="margin:30px"></p>')
  end

  def test_nonempty_spacers_keep_both_margins
    assert_equal 48, gap('<div style="height:3pt;margin:30px 0"></div>')
    assert_equal 48, gap('<div style="border-top:3pt solid #000;margin:30px 0"></div>')
  end

  def test_only_breaks_when_the_last_line_really_overflows
    html = '<p>1</p><div style="margin:20pt 0"></div><p>2</p>'
    options = { page_height: 100, page_margin_top: 20, page_margin_bottom: 20,
                css: "body,p {margin:0;line-height:18pt}" }
    assert_equal 1, render_pages(html, **options).size
    assert_equal 2, render_pages("#{html}<p>3</p>", **options).size
  end

  def test_vertical_child_margins_collapse_through_nested_parents
    assert_equal 63, gap('<div style="margin:30px"><div><p style="margin:10px">2</p></div></div>')
    assert_equal 63, gap('<div style="margin:10px"><p style="margin:30px">2</p></div>')
  end

  def test_spacing_only_blocks_collapse_on_its_own_edge
    assert_equal 73.5, gap('<div style="margin:30px;padding-top:3pt"><p style="margin:10px">2</p></div>')
    assert_equal 73.5, gap('<div style="margin:30px;border-bottom:3pt solid #000"><p style="margin:10px">2</p></div>')
    assert_equal 78, gap('<div style="margin:30px;overflow:hidden"><p style="margin:10px">2</p></div>')
  end

  def test_inline_block_border_in_a_float_follows_content_or_explicit_width
    assert_match(/24 1.5 re f/, column("請求"))
    assert_match(/50 1.5 re f/, column("請求", "width:50pt"))
  end

  def test_long_inline_block_wraps_at_the_column_edge
    page = column("請求請求請求")
    assert_match(/60 1.5 re f/, page)
    assert_equal 4, page.scan(" Td").size
  end

  def test_browser_link_is_blue_and_underlined_across_lines_only_inside_anchor
    page = render_pages('<p>1<a href="/">請求</a>2</p>', width: 26, css: "body {margin:0}").first
    assert_equal 2, page.scan("re f").size
    assert_equal 4, page.scan("0 0 0.933").size
  end

  def test_browser_link_can_override_color_and_decoration
    html = '<p><a>1</a><a href="/" style="color:#008000">2</a>3</p>'
    page = render_pages(html, css: "a {text-decoration:none}").first
    refute_includes page, "re f"
    assert_equal 1, page.scan("0 0.501").size
  end

  def test_row_background_is_behind_cells_and_repeated_headers
    header = '<tr style="background:#ccc"><th>1</th><th style="background:#fff">2</th></tr>'
    rows = '<tr style="background:#000"><td>3</td><td>1</td></tr>' * 8
    pages = render_pages("<table><thead>#{header}</thead><tbody>#{rows}</tbody></table>", page_height: 260)
    assert_operator pages.size, :>, 1
    pages.each do |page|
      assert_equal 1, page.scan("0.8 0.8 0.8 rg").size
      assert_includes page, "1 1 1 rg"
      assert_includes page, "0 0 0 rg"
    end
  end

  private

  def gap(content)
    page = render_pages("<p>1</p>#{content}<p>3</p>", css: "body,p {margin:0;line-height:18pt}").first
    positions = page.scan(/([\d.]+) Td/).flatten.map(&:to_f)
    positions.first - positions.last - 18
  end

  def column(text, style = "")
    html = <<~HTML
      <div><div style="float:left;width:60pt">
        <p style="display:inline-block;border-bottom:2px solid #000;#{style}">#{text}</p>
      </div><div style="float:right">1</div></div><p>2</p>
    HTML
    render_pages(html, css: "p {margin:0}").first
  end

  def render_pages(html, **)
    font_path = fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
    pdf_page_contents(Kumihan.render(html, html_defaults: :browser, font_path:, **))
  end
end
