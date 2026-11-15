# frozen_string_literal: true

require "test_helper"

class KumihanBlockLayoutTest < Minitest::Test
  def test_positions_blocks_using_their_measured_heights
    result = Kumihan::Layout::BlockLayout.new(text_box).layout(["ABC", "", "A\nB"])

    assert_equal [0, 30, 30], result.blocks.map(&:y_offset)
    heights = result.blocks.map { |block| block.text_layout.height }
    assert_equal [30, 0, 30], heights
    assert_equal 60, result.height
  end

  def test_includes_margins_padding_and_border_in_block_positions
    layout = Kumihan::Layout::BlockLayout.new(text_box, margin: 3, padding: 4, border: 2)
    result = layout.layout(%w[ABC A])

    assert_equal [9, 57], result.blocks.map(&:y_offset)
    assert_equal [9, 9], result.blocks.map(&:x_offset)
    assert_equal 81, result.height
    assert_equal [4, 4, 21, 40, 2], result.blocks.first.border_box.deconstruct
  end

  private

  def text_box
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    Kumihan::Layout::TextBox.new(metrics:, width: 11, font_size: 10, line_height: 15)
  end
end
