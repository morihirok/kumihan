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
        style = paragraph.style.except(:size)
        layout = @writer.text_box(paragraph.text, x:, y: y - font_size, width: @width, size: font_size, **style)
        layout.height + (size / 2.0)
      end

      def draw_table(table, x:, y:, size:)
        count = table.rows.first.length
        raise Error, "HTML table requires at least one column" if count.zero?

        columns = Array.new(count, @width.fdiv(count))
        @writer.table(table.rows, x:, y:, columns:, size:, header: table.header)
      end
    end
  end
end
