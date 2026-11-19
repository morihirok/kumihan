# frozen_string_literal: true

require "test_helper"

class KumihanMeasuredLayoutTest < Minitest::Test
  def test_draws_measured_paragraph_with_its_original_size
    writer = font_writer
    layout = writer.measure_text_blocks(["123"], width: 100, size: 24)
    bottom = writer.draw_paragraph(layout, x: 72, y: 720)

    assert_in_delta 691.2, bottom
    assert_includes pdf_page_contents(writer.render).first, "/F1 24 Tf 72 696 Td"
  end

  def test_draws_measured_table_with_its_original_size
    writer = font_writer
    layout = writer.measure_table([["123"]], columns: [100], size: 24)
    bottom = writer.draw_table(layout, x: 72, y: 720)

    assert_in_delta 683.2, bottom
    assert_includes pdf_page_contents(writer.render).first, "/F1 24 Tf 76 692 Td"
  end

  def test_rejects_mismatched_paragraph_and_block_sizes_before_drawing
    writer = font_writer
    layout = writer.measure_text_blocks(["123"], width: 100, size: 24)

    assert_raises(Kumihan::Error) { writer.draw_paragraph(layout, x: 72, y: 80, size: 12) }
    assert_raises(Kumihan::Error) { writer.draw_text_blocks(layout, x: 72, y: 720, size: 12) }
    assert_equal [""], pdf_page_contents(writer.render)
  end

  def test_rejects_mismatched_table_size_before_drawing
    writer = font_writer
    layout = writer.measure_table([["123"]], columns: [100], size: 24)

    assert_raises(Kumihan::Error) { writer.draw_table(layout, x: 72, y: 80, size: 12) }
    assert_equal [""], pdf_page_contents(writer.render)
  end

  private

  def font_writer
    Kumihan::Writer.new(font_path: fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf"))
  end
end
