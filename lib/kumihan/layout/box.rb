# frozen_string_literal: true

module Kumihan
  module Layout
    # Shared content width, insets and border geometry for flow boxes.
    class Box
      BorderBox = Data.define(:x_offset, :top_offset, :width, :height, :stroke_width) do
        def geometry(x:, top:)
          { x: x + x_offset, y: top - top_offset - height, width:, height: }
        end
      end
      SIDES = %i[top right bottom left].freeze
      EDGE_KEYS = SIDES.map { |side| :"border_#{side}" }.freeze
      STYLE_KEYS = (%i[margin padding border background border_color available_width] + EDGE_KEYS +
                    SIDES.flat_map { |side| [:"padding_#{side}", :"margin_#{side}"] }).freeze

      attr_reader :width, :background, :edges, :border_color

      def initialize(width:, **style)
        @border = nonnegative_points(style.fetch(:border, 0), "Border")
        @edges = style.slice(*EDGE_KEYS).freeze
        @border_color = style[:border_color]
        @background = style[:background]
        @padding = sides(style, :padding)
        @margin = sides(style, :margin)
        @width = constrained_width(width, style)
        distribute_margins(style[:available_width]) if @margin.value?(:auto)
      end

      def inset(side)
        @margin.fetch(side) + inner(side)
      end

      def fragment_border(height)
        border_box(0, height - inset(:top) - inset(:bottom))
      end

      def decorated?
        @border.positive? || @background || !@edges.empty?
      end

      def border_box(offset, height)
        return unless decorated?

        half = @border / 2
        width = @width + extra(:left, :right)
        height += extra(:top, :bottom)
        BorderBox.new(@margin[:left] + half, offset + @margin[:top] + half, width, height, @border)
      end

      private

      def constrained_width(width, style)
        preferred = content_width(width, style)
        return preferred unless style[:max_width]

        [preferred, content_width(style[:max_width], style)].min
      end

      def content_width(width, style)
        return remaining_width(style.fetch(:available_width)) unless width
        return width unless style[:box_sizing] == "border-box"

        width - inner(:left) - inner(:right)
      end

      def sides(style, property)
        SIDES.to_h do |side|
          value = style.fetch(:"#{property}_#{side}", style.fetch(property, 0))
          auto = property == :margin && %i[left right].include?(side) && value == :auto
          [side, auto ? :auto : nonnegative_points(value, property.capitalize)]
        end
      end

      def fixed_margins
        @margin.values_at(:left, :right).reject { |value| value == :auto }
      end

      def remaining_width(available)
        available - inner(:left) - inner(:right) - fixed_margins.sum
      end

      def distribute_margins(available)
        space = remaining_width(available) - @width
        share = [space, 0].max.fdiv(2 - fixed_margins.size)
        @margin.transform_values! { |value| value == :auto ? share : value }
      end

      def inner(side)
        edge = @edges[:"border_#{side}"]
        @padding.fetch(side) + (edge ? edge.first : @border)
      end

      def extra(first, last)
        inner(first) + inner(last) - @border
      end

      def nonnegative_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && !points.negative?

        raise Error, "#{label} must be a nonnegative finite number"
      end
    end
  end
end
