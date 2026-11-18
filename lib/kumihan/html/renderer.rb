# frozen_string_literal: true

require_relative "parser"
require_relative "../layout/table_layout"
require_relative "../layout/paragraph_paginator"
require_relative "../writer"

module Kumihan
  module Html
    # Maps a parsed report to the existing text and table writer APIs.
    class Renderer
      HEADING_SCALE = { "h1" => 2, "h2" => 1.5 }.freeze

      def initialize(writer, width:)
        @writer = writer
        @width = width
      end

      def draw(elements, x:, y:, size: 12)
        elements.each_with_index do |element, index|
          y = new_page_top if index.positive? && forced_break?(elements[index - 1], element)
          y = draw_element(element, x:, y:, size:) - (size / 2.0)
        end
      end

      private

      def forced_break?(previous, current)
        previous.style[:page_break_after] || current.style[:page_break_before]
      end

      def draw_element(element, x:, y:, size:)
        return draw_table(element, x:, y:, size:) if element.is_a?(Parser::Table)

        draw_paragraph(element, x:, y:, size:)
      end

      def draw_paragraph(paragraph, x:, y:, size:)
        font_size = paragraph.style.fetch(:size) { size * HEADING_SCALE.fetch(paragraph.tag, 1) }
        style = { width: @width }.merge(paragraph.style.except(:size, *Parser::PAGE_BREAK_KEYS))
        layout = @writer.measure_text_blocks([paragraph.text], size: font_size, **style)
        validate_paragraph_width(layout.blocks.first, Float(style.fetch(:width)), x)
        draw_paragraph_pages(layout, x:, y:, size: font_size)
      end

      def validate_paragraph_width(block, width, x)
        actual_width = block.text_layout.lines.map { |line| line.x_offset + line.width }.max || 0
        outer_width = width + (2 * block.x_offset)
        validate_page_width(x, [outer_width, block.x_offset + actual_width].max, "HTML paragraph")
      end

      def validate_page_width(x, width, label)
        return if x >= 0 && x + width <= Page::WIDTH + 1e-9

        raise Error, "#{label} exceeds the page width"
      end

      def draw_paragraph_pages(layout, x:, y:, size:)
        margin = Writer::PAGE_MARGIN
        paginator = Layout::ParagraphPaginator.new
        pages = paginator.paginate(layout, first_height: y - margin, page_height: Page::HEIGHT - (2 * margin))
        pages.each_with_index do |fragment, index|
          y = new_page_top if index.positive?
          next unless fragment

          @writer.draw_text_blocks(fragment, x:, y: y - size, size:)
          y -= fragment.height
        end
        y
      end

      def new_page_top
        @writer.new_page
        Page::HEIGHT - Writer::PAGE_MARGIN
      end

      def draw_table(table, x:, y:, size:)
        columns = resolve_columns(table.column_widths)
        validate_page_width(x, columns.sum, "HTML table")
        rows = table.rows.map { |row| table_cells(row) }
        header = table_cells(table.header) if table.header
        layout = @writer.measure_table(rows, columns:, size:, header:)
        @writer.draw_table(layout, x:, y:, size:)
      end

      def table_cells(row)
        row.map { |cell| Layout::TableLayout::CellText.new(cell.text, cell.align || :left) }
      end

      def resolve_columns(widths)
        remaining = @width - widths.compact.sum
        raise Error, "CSS column widths exceed the available table width" if remaining < -1e-9
        return widths unless widths.include?(nil)

        fallback = remaining.fdiv(widths.count(nil))
        widths.map { |width| width || fallback }
      end
    end
  end
end
