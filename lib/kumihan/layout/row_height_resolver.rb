# frozen_string_literal: true

module Kumihan
  module Layout
    # Stack measured rows before pagination. The outside gaps belong to the table.
    class RowHeightResolver
      def initialize(gap:)
        @gap = gap
      end

      def resolve(rows, header:, repeat_header:)
        offset = @gap
        measured = rows.map do |cells|
          row = TableLayout::Row.measured(cells, offset, @gap)
          offset += row.height
          row
        end
        heading = measured.shift if header
        TableLayout::Result.new(measured.freeze, offset, heading, repeat_header, @gap)
      end
    end
  end
end
