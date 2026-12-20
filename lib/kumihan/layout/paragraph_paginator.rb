# frozen_string_literal: true

require_relative "block_layout"

module Kumihan
  module Layout
    # Prefer moving a paragraph intact unless this would leave an empty page.
    class ParagraphPaginator
      TOLERANCE = 1e-9

      def paginate(layout, first_height:, page_height:, move_whole: true)
        return [layout] if fits?(layout.height, first_height)
        return [nil, layout] if move_whole && fits?(layout.height, page_height)

        split(layout.blocks.fetch(0), first_height:, page_height:)
      end

      private

      def split(block, first_height:, page_height:)
        lines = block.text_layout.lines
        page_count = line_capacity(block, page_height)
        raise Error, "One HTML paragraph line and its box cannot fit on a page" if page_count.zero? || lines.empty?

        first_count = line_capacity(block, first_height)
        first = fragment(block, lines.first(first_count)) if first_count.positive?
        rest = lines.drop(first_count).each_slice(page_count).map { |slice| fragment(block, slice) }
        [first, *rest]
      end

      def fits?(height, available)
        height - available <= TOLERANCE
      end

      def line_capacity(block, available)
        text = block.text_layout
        text_height = available - block.vertical_insets - text.height_adjustment
        capacity = (text_height + TOLERANCE).fdiv(text.line_height)
        capacity.clamp(0, text.lines.length).floor
      end

      def fragment(block, lines)
        fragment = block.with_lines(lines)
        BlockLayout::Result.new([fragment].freeze, fragment.height)
      end
    end
  end
end
