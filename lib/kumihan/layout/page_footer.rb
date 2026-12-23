# frozen_string_literal: true

module Kumihan
  module Layout
    # Resolve counters only after body pagination. Keep all three boxes disjoint.
    class PageFooter
      ALIGNMENT = { right: 1, center: 0.5, left: 0 }.freeze

      def initialize(rule, metrics:, width:, size:)
        _, right, @bottom, @left = rule.margins
        @boxes = rule.footers
        @metrics = metrics
        @width = width - @left - right
        @size = rule.font_size(size)
      end

      def draw(page, number, total)
        counters = { page: number, pages: total }
        limit = @left + @width
        ALIGNMENT.each do |position, factor|
          next unless (box = @boxes[position])

          text = box.tokens.map { |part| counters.fetch(part, part) }.join
          options = text_options(box.style)
          x = position_for(text, factor, limit, box.style, options)
          page.text(text, x:, **options)
          limit = x
        end
      end

      private

      def resolve(value, base)
        value.is_a?(Css::Declarations::Relative) ? value.points(base) : value
      end

      def text_options(style)
        size = resolve(style.fetch(:size, @size), @size)
        spacing = resolve(style.fetch(:letter_spacing, 0), size)
        raise Error, "Footer does not fit bottom margin" if size * 1.2 > @bottom

        { size:, spacing:, color: style[:color], y: baseline(style, size) }
      end

      def margin(style, key)
        value = resolve(style.fetch(key, 0), @width)
        raise Error, "Footer needs a numeric margin" unless value.is_a?(Numeric)

        value
      end

      def baseline(style, size)
        top = margin(style, :margin_top)
        bottom = margin(style, :margin_bottom)
        available = @bottom - top - bottom
        center = @bottom - top - ([available, size * 1.2].max / 2.0)
        y = center - (size * 0.35)
        raise Error, "Footer outside page" unless y.between?(size * 0.2, @bottom + size)

        y
      end

      def text_width(text, options)
        @metrics.string_width(text, font_size: options[:size]) + (text.length * options[:spacing])
      end

      def position_for(text, factor, limit, style, options)
        width = text_width(text, options)
        left = margin(style, :margin_left)
        right = margin(style, :margin_right)
        x = @left + left + ((@width - left - right - width) * factor)
        raise Error, "Footer exceeds available width" if x < @left || x + width > limit + 1e-9

        x
      end
    end
  end
end
