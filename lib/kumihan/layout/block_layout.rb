# frozen_string_literal: true

require_relative "box"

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
      Result = Data.define(:blocks, :height)

      STYLE_KEYS = Box::STYLE_KEYS

      def initialize(text_box, **style)
        @text_box = text_box
        @box = Box.new(width: text_box.width, **style)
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

      def place(paragraph, offset)
        text = @text_box.layout(paragraph)
        top = @box.inset(:top)
        left = @box.inset(:left)
        Block.new(text, offset + top, left, @box.border_box(offset, text.height), top + @box.inset(:bottom),
                  @box.background, left + @box.inset(:right), @box.edges, @box.border_color)
      end
    end
  end
end
