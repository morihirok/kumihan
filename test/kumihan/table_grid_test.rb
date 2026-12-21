# frozen_string_literal: true

require "test_helper"

class KumihanTableGridTest < Minitest::Test
  def test_skip_occupied_columns_and_resume_after_span
    merged = Kumihan::Layout::TableLayout::CellText.new("A", :left, colspan: 2, rowspan: 2)
    grid = Kumihan::Layout::TableGrid.new([[cell(1), merged, cell(1)], [cell(1), cell(1)], [cell(4)]])
    assert_equal [0, 3], grid.rows[1].map(&:column)
    assert_equal [0], grid.rows.last.map(&:column)
  end

  def test_rejects_overlapping_and_unfinished_spans
    merged = Kumihan::Layout::TableLayout::CellText.new("A", :left, colspan: 2, rowspan: 2)
    assert_raises(Kumihan::Error) { Kumihan::Layout::TableGrid.new([[cell(1), merged], [cell(3)]]) }
    assert_raises(Kumihan::Error) { Kumihan::Layout::TableGrid.new([[merged]]) }
  end

  def test_positions_cells_by_span_not_array_index
    cells = [cell(2), cell(1), cell(3)]
    grid = Kumihan::Layout::TableGrid.new([cells, [cell(6)]])
    assert_equal 6, grid.column_count
    first, second = grid.rows
    assert_equal [0, 2, 3], first.map(&:column)
    assert_equal cells, first.map(&:cell)
    assert_equal [0], second.map(&:column)
  end

  def test_rejects_incomplete_rows_and_explicit_width_mismatches
    assert_raises(Kumihan::Error) { Kumihan::Layout::TableGrid.new([[cell(2)], [cell(1)]]) }
    assert_raises(Kumihan::Error) { Kumihan::Layout::TableGrid.new([[cell(2)]], column_count: 3) }
  end

  private

  def cell(span)
    Kumihan::Layout::TableLayout::CellText.new("A", :left, colspan: span)
  end
end
