# frozen_string_literal: true

require "test_helper"

class KumihanTableGridTest < Minitest::Test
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
