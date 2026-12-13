# frozen_string_literal: true

require "test_helper"

class KumihanRenderTest < Minitest::Test
  def test_renders_html_fragment_to_binary_pdf
    pdf = Kumihan.render("<p>\u8acb\u6c42\u66f8</p>", font_path:)

    assert_equal Encoding::BINARY, pdf.encoding
    assert_pdf_document(pdf)
    assert_includes pdf_page_contents(pdf).first, "<000100020003> Tj"
  end

  def test_renders_complete_document_with_head_styles_and_custom_page
    pdf = Kumihan.render(document, font_path:, page_width: 220, page_height: 500, page_margin_top: 20, x: 20)

    assert_includes pdf, "/MediaBox [0 0 220 500]"
    assert_includes pdf_page_contents(pdf).first, "/F1 18 Tf 20 462 Td"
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

    assert_includes pdf_page_contents(pdf).first, "0 188 Td"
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

  def test_rejects_a_nowrap_span_wider_than_its_cell
    html = '<table><tr><td><span style="white-space: nowrap">123</span></td></tr></table>'
    error = assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, width: 20) }

    assert_includes error.message, "Unbreakable text exceeds the available width"
  end

  def test_renders_optional_font_faces_and_small_text_on_one_baseline
    html = "<p>1<strong>2</strong><small><em>3</em></small></p>"
    pdf = Kumihan.render(html, font_path:, bold_font_path: font_path, italic_font_path: font_path)
    page = pdf_page_contents(pdf).first

    assert_includes pdf, "/F2 "
    assert_includes pdf, "/F3 "
    assert_match(%r{/F1 12 Tf 72 708 Td.*\nBT /F2 12 Tf \S+ 708 Td.*\nBT /F3 9\.6 Tf \S+ 708 Td}, page)
  end

  def test_rejects_external_doctype_and_erb
    assert_raises(Kumihan::Error) { Kumihan.render('<!DOCTYPE html SYSTEM "local"><html><body /></html>', font_path:) }
    assert_raises(Kumihan::Error) { Kumihan.render("<p><%= title %></p>", font_path:) }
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
