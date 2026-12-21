# frozen_string_literal: true

require "test_helper"

class KumihanTableLayoutTest < Minitest::Test
  def test_rowspan_height_includes_only_internal_spacing
    table = table_layout(columns: [30, 30], spacing: [0, 2])
    span = Kumihan::Layout::TableLayout::CellText.new("A", :left, rowspan: 2, height: 50)
    result = table.layout([[span, "B"], ["C"]])
    rows = result.rows.first.rows
    assert_equal [28, 28], rows.map(&:box_height)
    assert_equal 58, rows.first.cells.first.span_height
    assert_equal 62, result.height
  end

  def test_spanning_cell_includes_inner_gap
    row = spaced_table.rows.first
    assert_equal [2, 56], row.cells.map(&:x_offset)
    assert_equal [52, 40], row.cells.map(&:width)
  end

  def test_rows_keep_outer_spacing_and_minimum_height
    result = spaced_table
    row = result.rows.first
    assert_equal 26, row.y_offset
    assert_equal 38, row.box_height
    assert_equal 67, result.height
  end

  def test_auto_columns_preserve_fixed_widths_and_skip_spanning_cells
    table = table_layout(columns: [31, 20, 31])
    span = Kumihan::Layout::TableLayout::CellText.new("AAA", :left, colspan: 2)
    result = table.layout([%w[A A A], [span, "AA"]], auto_columns: [0, 2])
    assert_equal [26, 20, 36], result.rows.first.cells.map(&:width)
  end

  def test_auto_columns_share_space_by_widest_line_including_header_and_padding
    table = table_layout(columns: [36, 36])
    rows = [%W[A\nA AA]]
    result = table.layout(rows, header: %w[AA A], auto_columns: true)
    assert_equal [36, 36], result.rows.first.cells.map(&:width)
    result = table_layout(columns: [31, 31]).layout(rows, auto_columns: true)
    assert_equal [26, 36], result.rows.first.cells.map(&:width)
  end

  def test_auto_columns_keep_fixed_fallback_when_wrapping_is_needed
    result = table_layout.layout([%w[AAAAAA A]], auto_columns: true)
    assert_equal [19, 30], result.rows.first.cells.map(&:width)
  end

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

  def spaced_table
    table = table_layout(columns: [20, 30, 40], spacing: [2, 3])
    span = Kumihan::Layout::TableLayout::CellText.new("A", :left, colspan: 2, height: 30)
    table.layout([[span, "B"]], header: %w[A B C])
  end

  def table_layout(columns: [19, 30], spacing: [0, 0])
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    Kumihan::Layout::TableLayout.new(metrics:, columns:, font_size: 10, spacing:)
  end
end
