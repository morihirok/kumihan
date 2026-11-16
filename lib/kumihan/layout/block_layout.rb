# frozen_string_literal: true

module Kumihan
  module Layout
    # Stacks measured text boxes using offsets down from the first baseline.
    class BlockLayout
      Block = Data.define(:text_layout, :y_offset, :x_offset, :border_box) do
        def with_lines(lines)
          fragment = text_layout.with(lines: lines.freeze)
          border = border_box&.with(height: border_box.height - text_layout.height + fragment.height)
          with(text_layout: fragment, border_box: border)
        end
      end
      BorderBox = Data.define(:x_offset, :top_offset, :width, :height, :stroke_width)
      Result = Data.define(:blocks, :height)

      def initialize(text_box, margin: 0, padding: 0, border: 0)
        @text_box = text_box
        @margin = nonnegative_points(margin, "Margin")
        @padding = nonnegative_points(padding, "Padding")
        @border = nonnegative_points(border, "Border")
      end

      def layout(paragraphs)
        height = 0
        blocks = paragraphs.map do |paragraph|
          block = place(paragraph, height)
          height += block.text_layout.height + (2 * inset)
          block
        end
        Result.new(blocks.freeze, height)
      end

      private

      def place(paragraph, offset)
        text_layout = @text_box.layout(paragraph)
        Block.new(text_layout, offset + inset, inset, border_box(offset, text_layout.height))
      end

      def inset
        @margin + @padding + @border
      end

      def border_box(offset, height)
        return if @border.zero?

        edge = @margin + (@border / 2)
        extra = (2 * @padding) + @border
        BorderBox.new(edge, offset + edge, @text_box.width + extra, height + extra, @border)
      end

      def nonnegative_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && !points.negative?

        raise Error, "#{label} must be a nonnegative finite number"
      end
    end
  end
end
