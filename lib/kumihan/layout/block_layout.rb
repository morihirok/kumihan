# frozen_string_literal: true

module Kumihan
  module Layout
    # Stacks measured text boxes using offsets down from the first baseline.
    class BlockLayout
      Block = Data.define(:text_layout, :y_offset, :x_offset, :border_box, :vertical_insets, :background,
                          :horizontal_insets, :edges, :border_color) do
        def height
          text_layout.height + vertical_insets
        end

        def with_lines(lines)
          fragment = text_layout.with(lines: lines.freeze)
          border = border_box&.with(height: border_box.height - text_layout.height + fragment.height)
          with(text_layout: fragment, border_box: border)
        end
      end
      BorderBox = Data.define(:x_offset, :top_offset, :width, :height, :stroke_width) do
        def geometry(x:, top:)
          { x: x + x_offset, y: top - top_offset - height, width:, height: }
        end
      end
      Result = Data.define(:blocks, :height)

      SIDES = %i[top right bottom left].freeze
      EDGE_KEYS = SIDES.map { |side| :"border_#{side}" }.freeze
      STYLE_KEYS = (%i[margin padding border background border_color available_width] + EDGE_KEYS +
                    SIDES.flat_map { |side| [:"padding_#{side}", :"margin_#{side}"] }).freeze

      def initialize(text_box, **style)
        @text_box = text_box
        @border = nonnegative_points(style.fetch(:border, 0), "Border")
        @edges = style.slice(*EDGE_KEYS).freeze
        @border_color = style[:border_color]
        @background = style[:background]
        @padding = sides(style, :padding)
        @margin = sides(style, :margin)
        distribute_margins(style[:available_width]) if @margin.value?(:auto)
      end

      def layout(paragraphs)
        height = 0
        blocks = paragraphs.map do |paragraph|
          block = place(paragraph, height)
          height += block.height
          block
        end
        Result.new(blocks.freeze, height)
      end

      private

      def sides(style, property)
        SIDES.to_h do |side|
          value = style.fetch(:"#{property}_#{side}", style.fetch(property, 0))
          auto = property == :margin && %i[left right].include?(side) && value == :auto
          [side, auto ? :auto : nonnegative_points(value, property.capitalize)]
        end
      end

      def distribute_margins(available)
        fixed = @margin.values_at(:left, :right).reject { |value| value == :auto }
        space = available - @text_box.width - inner(:left) - inner(:right) - fixed.sum
        share = [space, 0].max.fdiv(2 - fixed.size)
        @margin.transform_values! { |value| value == :auto ? share : value }
      end

      def inner(side)
        edge = @edges[:"border_#{side}"]
        @padding.fetch(side) + (edge ? edge.first : @border)
      end

      def inset(side)
        @margin.fetch(side) + inner(side)
      end

      def place(paragraph, offset)
        text = @text_box.layout(paragraph)
        top = inset(:top)
        left = inset(:left)
        Block.new(text, offset + top, left, border_box(offset, text.height), top + inset(:bottom),
                  @background, left + inset(:right), @edges, @border_color)
      end

      def extra(first, last)
        inner(first) + inner(last) - @border
      end

      def border_box(offset, height)
        return if @border.zero? && !@background && @edges.empty?

        half = @border / 2
        width = @text_box.width + extra(:left, :right)
        height += extra(:top, :bottom)
        BorderBox.new(@margin[:left] + half, offset + @margin[:top] + half, width, height, @border)
      end

      def nonnegative_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && !points.negative?

        raise Error, "#{label} must be a nonnegative finite number"
      end
    end
  end
end
