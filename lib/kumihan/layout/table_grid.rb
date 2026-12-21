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
        @occupied = Hash.new(0)
        @rows = rows.each_with_index.map { |row, index| place(row, index, &normalize) }.freeze
        raise Error, "Rowspan extends beyond the table" if @occupied.values.any? { |limit| limit > rows.size }
      end

      private

      def place(row, index)
        column = 0
        placements = row.map do |value|
          cell = block_given? ? yield(value) : value
          column = next_column(column, index)
          position = reserve(cell, column, index)
          column += cell.colspan
          position
        end
        validate_count(next_column(column, index))
        placements.freeze
      end

      def next_column(column, index)
        column += 1 while @occupied[column] > index
        column
      end

      def reserve(cell, column, index)
        limit = column + cell.colspan
        validate_count(limit) if @column_count && limit > @column_count
        mark_columns(column...limit, index, cell.rowspan) unless @occupied.empty? && cell.rowspan == 1
        Placement.new(cell, column, cell.colspan)
      end

      def mark_columns(range, index, rowspan)
        range.each do |column|
          raise Error, "Table spans overlap" if @occupied[column] > index

          @occupied[column] = index + rowspan if rowspan > 1
        end
      end

      def validate_count(count)
        @column_count ||= count
        return if count.positive? && count == @column_count

        raise Error, @error_message || "Table rows must cover #{@column_count} columns"
      end
    end
  end
end
