# frozen_string_literal: true

module Kumihan
  module Layout
    # Logical positions are independent of column widths and page coordinates.
    class TableGrid
      Placement = Data.define(:cell, :column, :span)

      attr_reader :rows, :column_count

      def initialize(rows, column_count: nil, error_message: nil, &normalize)
        @column_count = column_count
        @error_message = error_message
        @rows = rows.map { |row| place(row, &normalize) }.freeze
      end

      private

      def place(row)
        column = 0
        placements = row.map do |value|
          cell = block_given? ? yield(value) : value
          position = Placement.new(cell, column, cell.colspan)
          column += cell.colspan
          position
        end
        validate_count(column)
        placements.freeze
      end

      def validate_count(count)
        @column_count ||= count
        return if count.positive? && count == @column_count

        raise Error, @error_message || "Table rows must cover #{@column_count} columns"
      end
    end
  end
end
