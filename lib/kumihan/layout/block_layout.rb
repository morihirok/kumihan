# frozen_string_literal: true

module Kumihan
  module Layout
    # Stacks measured text boxes using offsets down from the first baseline.
    class BlockLayout
      Block = Data.define(:text_layout, :y_offset, :x_offset, :border_box, :vertical_insets, :background) do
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

      def initialize(text_box, margin: 0, padding: 0, border: 0, **style)
        @text_box = text_box
        @margin = nonnegative_points(margin, "Margin")
        @padding = nonnegative_points(padding, "Padding")
        @border = nonnegative_points(border, "Border")
        initialize_box_style(**style)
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

      def initialize_box_style(margin_top: @margin, margin_bottom: @margin, background: nil)
        @margin_top = nonnegative_points(margin_top, "Top margin")
        @margin_bottom = nonnegative_points(margin_bottom, "Bottom margin")
        @background = background
      end

      def place(paragraph, offset)
        text_layout = @text_box.layout(paragraph)
        top = @margin_top + @padding + @border
        total = top + @margin_bottom + @padding + @border
        Block.new(text_layout, offset + top, inset, border_box(offset, text_layout.height), total, @background)
      end

      def inset
        @margin + @padding + @border
      end

      def border_box(offset, height)
        return if @border.zero? && !@background

        edge = @margin + (@border / 2)
        extra = (2 * @padding) + @border
        BorderBox.new(edge, offset + @margin_top + (@border / 2), @text_box.width + extra, height + extra, @border)
      end

      def nonnegative_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && !points.negative?

        raise Error, "#{label} must be a nonnegative finite number"
      end
    end
  end
end
