# frozen_string_literal: true

module Kumihan
  module Layout
    # Stack measured rows before pagination. The outside gaps belong to the table.
    class RowHeightResolver
      def initialize(gap:)
        @gap = gap
      end

      def resolve(rows, header_count:, repeat_header: true, footer_count: 0, row_breaks: [])
        heights = resolve_heights(rows, header_count) if spanning?(rows)
        measured = stack(rows, heights)
        height = table_height(measured)
        heading = group(measured.shift(header_count))
        footer = group(measured.pop(footer_count))
        body = paginate_rows(measured, heights, row_breaks)
        TableLayout::Result.new(body, height, heading, repeat_header, @gap, footer)
      end

      def remeasure(rows)
        stack(rows, resolve_heights(rows, 0))
      end

      private

      def paginate_rows(rows, heights, breaks)
        return heights ? body_groups(rows) : rows.freeze if breaks.empty?

        sections = RowGroupSplitter.new(rows).sections(breaks)
        sections.each_with_index.flat_map do |section, index|
          section[0] = section.first.with(break_before: true) if index.positive?
          body_groups(section)
        end.freeze
      end

      def table_height(rows)
        rows.empty? ? @gap : rows.last.y_offset + rows.last.height
      end

      def spanning?(rows)
        rows.any? { |row| row.any? { |cell| cell.rowspan > 1 } }
      end

      def stack(rows, heights)
        offset = @gap
        rows.each_with_index.map do |cells, index|
          row = build_row(cells, heights, index, offset)
          offset += row.height
          row
        end
      end

      def base_height(row)
        row.reject { |cell| cell.rowspan > 1 }.map(&:height).max || 0
      end

      def resolve_heights(rows, header_count)
        heights = rows.map { |row| base_height(row) }
        rows.each_with_index do |row, index|
          limit = index < header_count ? header_count : rows.size
          row.each do |cell|
            next if cell.rowspan == 1
            raise Error, "Rowspan extends beyond the row group" if index + cell.rowspan > limit

            grow(heights, index, cell)
          end
        end
        heights
      end

      # Distribute only the unmet height, counting internal gaps exactly once.
      def grow(heights, index, cell)
        span = cell.rowspan
        extra = cell.height - span_height(heights, index, span)
        return unless extra.positive?

        span.times { |step| heights[index + step] += extra.fdiv(span) }
      end

      def span_height(heights, index, span)
        heights.slice(index, span).sum + ((span - 1) * @gap)
      end

      def build_row(cells, heights, index, offset)
        return TableLayout::Row.measured(cells, offset, @gap) unless heights

        placed = cells.map do |cell|
          next cell if cell.rowspan == 1

          cell.with(span_height: span_height(heights, index, cell.rowspan))
        end
        TableLayout::Row.new(placed.freeze, offset, heights[index], @gap, false)
      end

      # Intersecting spans bind all connected rows into one pagination unit.
      def body_groups(rows)
        last = 0
        groups = rows.each_with_index.slice_after do |row, index|
          row.cells.each { |cell| last = [last, index + cell.rowspan - 1].max }
          index == last
        end
        groups.map { |pairs| group(pairs.map(&:first)) }.freeze
      end

      def group(rows)
        rows.size > 1 ? TableLayout::RowGroup.new(rows.freeze) : rows.first
      end
    end
  end
end
