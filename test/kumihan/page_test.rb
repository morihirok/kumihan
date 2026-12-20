# frozen_string_literal: true

require "test_helper"

class KumihanPageTest < Minitest::Test
  def test_line_width_preserves_pdf_points
    page = Kumihan::Page.new
    page.line_width(1)

    assert_includes page.content_stream.to_pdf_object, "1 w"
  end

  def test_has_a4_portrait_size_by_default
    page = Kumihan::Page.new

    assert_equal 595.28, page.width
    assert_equal 841.89, page.height
  end

  def test_collects_drawing_commands_in_content_stream
    page = Kumihan::Page.new
    page.fill_color(red: 0.9, green: 0.95, blue: 1)
    page.fill_rect(x: 68, y: 710, width: 240, height: 28)
    page.text("Page Text", x: 72, y: 720)

    content = page.content_stream.to_pdf_object

    assert_includes content, "0.9 0.95 1 rg"
    assert_includes content, "68 710 240 28 re f"
    assert_includes content, "BT /F1 12 Tf 72 720 Td (Page Text) Tj ET"
  end

  def test_builds_page_pdf_object
    page = Kumihan::Page.new

    pdf_object = page.to_pdf_object(**page_references)

    assert_includes pdf_object, "<< /Type /Page"
    assert_includes pdf_object, "/Parent 2 0 R"
    assert_includes pdf_object, "/MediaBox [0 0 595.28 841.89]"
    assert_includes pdf_object, "/Resources << /Font << /F1 5 0 R >> >>"
    assert_includes pdf_object, "/Contents 4 0 R"
  end

  private

  def pdf_object_reference(number)
    Kumihan::PdfObject.new(number:)
  end

  def page_references
    {
      parent: pdf_object_reference(2),
      content: pdf_object_reference(4),
      font: pdf_object_reference(5)
    }
  end
end
