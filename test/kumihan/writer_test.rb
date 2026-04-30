# frozen_string_literal: true

require "test_helper"

class KumihanWriterTest < Minitest::Test
  def test_renders_minimum_pdf
    writer = Kumihan::Writer.new
    writer.text("Hello Kumihan", x: 72, y: 720, size: 12)

    pdf = writer.render

    assert_pdf_document pdf
    assert_includes pdf, "(Hello Kumihan) Tj"
  end

  def test_escapes_ascii_pdf_text
    writer = Kumihan::Writer.new
    writer.text("Total (JPY) \\ 1000", x: 72, y: 720, size: 12)

    pdf = writer.render

    assert_includes pdf, "(Total \\(JPY\\) \\\\ 1000) Tj"
  end

  def test_renders_line
    writer = Kumihan::Writer.new
    writer.line(x1: 72, y1: 700, x2: 300, y2: 700)

    pdf = writer.render

    assert_includes pdf, "72 700 m 300 700 l S"
  end

  def test_renders_rectangle
    writer = Kumihan::Writer.new
    writer.rect(x: 72, y: 620, width: 200, height: 50)

    pdf = writer.render

    assert_includes pdf, "72 620 200 50 re S"
  end

  def test_renders_filled_rectangle
    writer = Kumihan::Writer.new
    writer.fill_rect(x: 72, y: 620, width: 200, height: 50)

    pdf = writer.render

    assert_includes pdf, "72 620 200 50 re f"
  end

  def test_renders_line_width
    writer = Kumihan::Writer.new
    writer.line_width(2.5)

    pdf = writer.render

    assert_includes pdf, "2.5 w"
  end

  def test_renders_stroke_color
    writer = Kumihan::Writer.new
    writer.stroke_color(red: 0.1, green: 0.3, blue: 0.8)

    pdf = writer.render

    assert_includes pdf, "0.1 0.3 0.8 RG"
  end

  def test_renders_fill_color
    writer = Kumihan::Writer.new
    writer.fill_color(red: 0.9, green: 0.95, blue: 1)

    pdf = writer.render

    assert_includes pdf, "0.9 0.95 1 rg"
  end

  def test_starts_with_one_page
    writer = Kumihan::Writer.new

    assert_equal 1, writer.page_count
  end

  def test_new_page_switches_current_page
    writer = Kumihan::Writer.new
    writer.text("First page", x: 72, y: 720)
    writer.new_page
    writer.text("Second page", x: 72, y: 720)

    pdf = writer.render

    assert_equal 2, writer.page_count
    assert_equal 2, pdf_page_count(pdf)
    assert_pdf_stream_includes pdf, 0, "(First page) Tj"
    assert_pdf_stream_includes pdf, 1, "(Second page) Tj"
  end

  def test_renders_multiple_page_references
    writer = Kumihan::Writer.new
    writer.text("First page", x: 72, y: 720)
    writer.new_page
    writer.text("Second page", x: 72, y: 720)

    pdf = writer.render

    assert_pdf_includes_all(pdf, multi_page_references)
  end

  private

  def multi_page_references
    [
      "/Kids [4 0 R 6 0 R]",
      "/Contents 5 0 R",
      "/Contents 7 0 R"
    ]
  end
end
