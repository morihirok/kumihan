# frozen_string_literal: true

module Kumihan
  module Layout
    # Allocate unspecified widths first, then fit eligible columns to unwrapped content.
    class ColumnWidthResolver
      def self.reserve_span(widths, start, span, target)
        group = widths.slice(start, span)
        remaining = target - group.compact.sum
        return unless remaining.positive? && group.include?(nil)

        share = remaining.fdiv(group.count(nil))
        widths[start, span] = group.map { |width| width || share }
      end

      def self.distribute(widths, width)
        remaining = width - widths.compact.sum
        raise WidthOverflow, "Column widths exceed the available table width" if remaining < -1e-9
        return widths unless widths.include?(nil)

        fallback = remaining.fdiv(widths.count(nil))
        widths.map { |value| value || fallback }
      end

      def initialize(widths, gap:)
        raise Error, "Expected at least one table column" if widths.empty?

        @gap = gap
        @widths = widths.map { |width| column_width(width) }.freeze
      end

      def resolve(grid, flexible: false, &measure)
        widths = flexible ? fit(grid, flexible, &measure) : @widths
        offset = @gap
        widths.map do |width|
          column = TableLayout::Column.new(offset, width)
          offset += width + @gap
          column
        end.freeze
      end

      private

      def column_width(value)
        width = Float(value, exception: false)
        return width if width&.finite? && width.positive?

        raise Error, "Table column widths must be positive finite lengths"
      end

      def fit(grid, flexible, &)
        # Legacy auto sizing only applies to complete rows without spans.
        if flexible == true
          return @widths unless grid.rows.all? { |row| row.size == grid.column_count }

          flexible = @widths.each_index.to_a
        end
        scale(flexible, preferred_widths(grid, &))
      end

      def preferred_widths(grid)
        widths = Array.new(grid.column_count, 0)
        grid.rows.each do |row|
          row.each do |slot|
            next unless slot.span == 1

            widths[slot.column] = [widths[slot.column], yield(slot.cell)].max
          end
        end
        widths
      end

      def scale(indices, preferred)
        available = @widths.values_at(*indices).sum
        total = preferred.values_at(*indices).sum
        return @widths if total > available || indices.any? { |index| preferred[index].zero? }

        widths = @widths.dup
        indices.each { |index| widths[index] = column_width(preferred[index] * available.fdiv(total)) }
        widths
      end
    end
  end
end
