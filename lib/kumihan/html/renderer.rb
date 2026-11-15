# frozen_string_literal: true

require_relative "parser"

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
        raise Error, "An HTML table must be the final block" if elements[0...-1].any?(Parser::Table)

        elements.each do |element|
          if element.is_a?(Parser::Table)
            draw_table(element, x:, y:, size:)
          else
            y -= draw_paragraph(element, x:, y:, size:)
          end
        end
      end

      private

      def draw_paragraph(paragraph, x:, y:, size:)
        font_size = paragraph.style.fetch(:size) { size * HEADING_SCALE.fetch(paragraph.tag, 1) }
        style = { width: @width }.merge(paragraph.style.except(:size))
        layout = @writer.text_blocks([paragraph.text], x:, y: y - font_size, size: font_size, **style)
        layout.height + (size / 2.0)
      end

      def draw_table(table, x:, y:, size:)
        columns = resolve_columns(table.column_widths)
        @writer.table(table.rows, x:, y:, columns:, size:, header: table.header)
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
