# frozen_string_literal: true

require "test_helper"

class KumihanPdfContentStreamTest < Minitest::Test
  def test_wraps_commands_with_correct_length
    stream = Kumihan::Pdf::ContentStream.new
    stream.line_width(2)
    stream.stroke_color(red: 0.1, green: 0.3, blue: 0.8)

    pdf_object = stream.to_pdf_object

    assert_includes pdf_object, "<< /Length 18 >>"
    assert_includes pdf_object, "stream\n2 w\n0.1 0.3 0.8 RG\nendstream"
  end

  def test_preserves_drawing_command_order
    stream = Kumihan::Pdf::ContentStream.new
    stream.fill_color(red: 0.9, green: 0.95, blue: 1)
    stream.fill_rect(x: 68, y: 710, width: 240, height: 28)
    stream.text("Layered", x: 72, y: 720, size: 12)

    pdf_object = stream.to_pdf_object

    assert_in_order(pdf_object, *layered_commands)
  end

  def test_escapes_pdf_text
    stream = Kumihan::Pdf::ContentStream.new
    stream.text("Total (JPY) \\ 1000", x: 72, y: 720)

    assert_includes stream.to_pdf_object, "(Total \\(JPY\\) \\\\ 1000) Tj"
  end

  private

  def assert_in_order(text, *patterns)
    positions = patterns.map { |pattern| text.index(pattern) }

    assert positions.all?, "Expected all patterns to be present: #{patterns.inspect}"
    assert_equal positions.sort, positions
  end

  def layered_commands
    [
      "0.9 0.95 1 rg",
      "68 710 240 28 re f",
      "BT /F1 12 Tf 72 720 Td (Layered) Tj ET"
    ]
  end
end
