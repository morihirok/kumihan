# frozen_string_literal: true

require "test_helper"

class KumihanTableLayoutTest < Minitest::Test
  def test_wraps_to_fixed_columns_and_uses_the_tallest_cell
    first = table_layout.layout([%w[ABC A]]).rows.first

    assert_equal [0, 19], first.cells.map(&:x_offset)
    assert_equal %w[AB C], first.cells.first.text_layout.lines.map(&:text)
    assert_equal 32, first.height
  end

  def test_positions_next_row_after_wrapping_and_gives_empty_rows_a_line_height
    result = table_layout.layout([["ABC", "A"], ["", ""]])
    second = result.rows.last

    assert_equal [32, 20], [second.y_offset, second.height]
    assert_equal 52, result.height
  end

  def test_rejects_rows_with_the_wrong_cell_count
    assert_raises(Kumihan::Error) { table_layout.layout([["A"]]) }
  end

  def test_rejects_a_column_with_no_room_for_text
    assert_raises(Kumihan::Error) { table_layout(columns: [8]).layout([["A"]]) }
  end

  def test_checks_overflow_against_the_width_after_padding
    error = assert_raises(Kumihan::Error) { table_layout(columns: [12]).layout([["A"]]) }

    assert_includes error.message, "exceeds the cell content width"
  end

  def test_allows_text_to_fill_the_exact_content_width
    cell = table_layout(columns: [13]).layout([["A"]]).rows.first.cells.first

    assert_equal 5, cell.text_layout.lines.first.width
  end

  private

  def table_layout(columns: [19, 30])
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    Kumihan::Layout::TableLayout.new(metrics:, columns:, font_size: 10)
  end
end
