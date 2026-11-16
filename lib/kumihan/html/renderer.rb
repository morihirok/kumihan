# frozen_string_literal: true

require_relative "parser"
require_relative "../layout/table_layout"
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
        elements.each do |element|
          bottom = if element.is_a?(Parser::Table)
                     draw_table(element, x:, y:, size:)
                   else
                     draw_paragraph(element, x:, y:, size:)
                   end
          y = bottom - (size / 2.0)
        end
      end

      private

      def draw_paragraph(paragraph, x:, y:, size:)
        font_size = paragraph.style.fetch(:size) { size * HEADING_SCALE.fetch(paragraph.tag, 1) }
        style = { width: @width }.merge(paragraph.style.except(:size))
        layout = @writer.measure_text_blocks([paragraph.text], size: font_size, **style)
        top = paragraph_top(y, layout.height)
        @writer.draw_text_blocks(layout, x:, y: top - font_size, size: font_size)
        top - layout.height
      end

      def paragraph_top(top, height)
        margin = Writer::PAGE_MARGIN
        return top if height <= top - margin + 1e-9

        fresh_top = Page::HEIGHT - margin
        raise Error, "HTML paragraph is too tall for a page" if height > fresh_top - margin

        @writer.new_page
        fresh_top
      end

      def draw_table(table, x:, y:, size:)
        columns = resolve_columns(table.column_widths)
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
