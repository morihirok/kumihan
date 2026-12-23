# frozen_string_literal: true

require "test_helper"

class KumihanBrowserFlowTest < Minitest::Test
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

  def render_pages(html, **)
    font_path = fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
    pdf_page_contents(Kumihan.render(html, html_defaults: :browser, font_path:, **))
  end
end
