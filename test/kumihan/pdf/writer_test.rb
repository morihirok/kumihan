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

  def test_renders_line
    writer = Kumihan::Pdf::Writer.new
    writer.line(x1: 72, y1: 700, x2: 300, y2: 700)

    pdf = writer.render

    assert_includes pdf, "72 700 m 300 700 l S"
  end

  def test_renders_rectangle
    writer = Kumihan::Pdf::Writer.new
    writer.rect(x: 72, y: 620, width: 200, height: 50)

    pdf = writer.render

    assert_includes pdf, "72 620 200 50 re S"
  end

  def test_renders_filled_rectangle
    writer = Kumihan::Pdf::Writer.new
    writer.fill_rect(x: 72, y: 620, width: 200, height: 50)

    pdf = writer.render

    assert_includes pdf, "72 620 200 50 re f"
  end

  def test_renders_line_width
    writer = Kumihan::Pdf::Writer.new
    writer.line_width(2.5)

    pdf = writer.render

    assert_includes pdf, "2.5 w"
  end

  def test_renders_stroke_color
    writer = Kumihan::Pdf::Writer.new
    writer.stroke_color(red: 0.1, green: 0.3, blue: 0.8)

    pdf = writer.render

    assert_includes pdf, "0.1 0.3 0.8 RG"
  end

  def test_renders_fill_color
    writer = Kumihan::Pdf::Writer.new
    writer.fill_color(red: 0.9, green: 0.95, blue: 1)

    pdf = writer.render

    assert_includes pdf, "0.9 0.95 1 rg"
  end
end
