# frozen_string_literal: true

require "test_helper"

class KumihanBrowserFlowTest < Minitest::Test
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
