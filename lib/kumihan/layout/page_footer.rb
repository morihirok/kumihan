# frozen_string_literal: true

module Kumihan
  module Layout
    # Resolve counters only after body pagination. Keep all three boxes disjoint.
    class PageFooter
      ALIGNMENT = { right: 1, center: 0.5, left: 0 }.freeze

      def initialize(rule, metrics:, width:, size:)
        _, right, bottom, left = rule.margins
        @boxes = rule.footers
        @metrics = metrics
        @left = left
        @width = width - left - right
        @size = rule.font_size(size)
        raise Error, "Footer does not fit bottom margin" if @size * 1.2 > bottom

        @baseline = (bottom / 2.0) - (@size * 0.35)
      end

      def draw(page, number, total)
        counters = { page: number, pages: total }
        limit = @left + @width
        ALIGNMENT.each do |position, factor|
          tokens = @boxes[position]
          next unless tokens

          text = tokens.map { |part| counters.fetch(part, part) }.join
          x = position_for(text, factor, limit)

          page.text(text, x:, y: @baseline, size: @size)
          limit = x
        end
      end

      private

      def position_for(text, factor, limit)
        width = @metrics.string_width(text, font_size: @size)
        x = @left + ((@width - width) * factor)
        raise Error, "Footer exceeds available width" if x < @left || x + width > limit + 1e-9

        x
      end
    end
  end
end
