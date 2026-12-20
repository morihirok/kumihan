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
        text = block.text_layout
        space = page_height - block.vertical_insets
        raise Error, "One HTML paragraph line and its box cannot fit on a page" if text.capacity(space).zero?

        count = text.capacity(first_height - block.vertical_insets)
        slices = text.slices_after(count, space)
        avoid_widow(slices, text, space)
        pages = slices.map { |lines| fragment(block, lines) }
        pages.unshift(nil) if count.zero?
        pages
      end

      def avoid_widow(slices, text, space)
        previous, last = slices.last(2)
        return unless last&.one? && previous.size >= 3

        pair = text.with(lines: [previous.last, last.first])
        last.unshift(previous.pop) if fits?(pair.height, space)
      end

      def fits?(height, available)
        height - available <= TOLERANCE
      end

      def fragment(block, lines)
        fragment = block.with_lines(lines)
        BlockLayout::Result.new([fragment].freeze, fragment.height)
      end
    end
  end
end
