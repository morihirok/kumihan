# frozen_string_literal: true

require "test_helper"

class KumihanTableSizingTest < Minitest::Test
  MeasuredCell = Data.define(:height) do
    def rowspan = 1
  end

  def test_remaining_width_is_shared_without_editing_inputs
    widths = [nil, 30, nil].freeze
    assert_equal [35, 30, 35], Kumihan::Layout::ColumnWidthResolver.distribute(widths, 100)
    assert_raises(Kumihan::Error) { Kumihan::Layout::ColumnWidthResolver.distribute(widths, 29) }
  end

  def test_row_offsets_include_header_and_trailing_gap
    rows = [[MeasuredCell.new(10)], [MeasuredCell.new(5), MeasuredCell.new(15)], [MeasuredCell.new(20)]]
    resolver = Kumihan::Layout::RowHeightResolver.new(gap: 2)
    result = resolver.resolve(rows, header_count: 1, repeat_header: false)
    assert_equal 2, result.header.y_offset
    assert_equal [14, 31], result.rows.map(&:y_offset)
    assert_equal 53, result.height
    refute result.repeat_header
  end
end
