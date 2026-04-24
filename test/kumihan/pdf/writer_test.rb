# frozen_string_literal: true

require "test_helper"

class KumihanPdfWriterTest < Minitest::Test
  def test_renders_minimum_pdf
    writer = Kumihan::Pdf::Writer.new
    writer.text("Hello Kumihan", x: 72, y: 720, size: 12)

    pdf = writer.render

    assert pdf.start_with?("%PDF-")
    assert_includes pdf, "xref"
    assert_includes pdf, "trailer"
    assert_includes pdf, "(Hello Kumihan) Tj"
  end

  def test_escapes_ascii_pdf_text
    writer = Kumihan::Pdf::Writer.new
    writer.text("Total (JPY) \\ 1000", x: 72, y: 720, size: 12)

    pdf = writer.render

    assert_includes pdf, "(Total \\(JPY\\) \\\\ 1000) Tj"
  end
end
