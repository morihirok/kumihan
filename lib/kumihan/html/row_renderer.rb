# frozen_string_literal: true

module Kumihan
  module Html
    # Measures each row before committing any of its items to a page.
    class Renderer
      RowItem = Data.define(:width, :height, :layout, :source)

      private

      def draw_row(element, x:, y:, size:)
        element.lines.each do |items|
          measured = items.map { |item| measure_item(item, size) }
          wrap_items(measured).each do |line|
            y = draw_item_line(line, element.style, x:, y:)
          end
        end
        y
      end

      def wrap_items(items)
        used = 0
        items.slice_before do |item|
          raise Error, "Inline item exceeds layout width" if item.width > @width + 1e-9

          wrap = used + item.width > @width + 1e-9
          used = (wrap ? 0 : used) + item.width
          wrap
        end
      end

      def draw_item_line(line, style, x:, y:)
        height = line.map(&:height).max
        top = @writer.row_top(y, height)
        width = line.sum(&:width)
        left = row_left(style, x, width)
        validate_page_width(left, width, "HTML row")
        line.each do |item|
          paint_item(item, left, top)
          left += item.width
        end
        top - height
      end

      def row_left(style, x, width)
        offset = Layout::TextBox::ALIGNMENT.fetch(style.fetch(:align, "left"))
        x + ((@width - width) * offset)
      end

      def paint_item(item, x, y)
        return @writer.draw_paragraph(item.layout, x:, y:) if item.layout

        @writer.draw_image(item.source, x:, y:, width: item.width, height: item.height)
      end

      def measure_item(item, size)
        if item.is_a?(Parser::Image)
          width, height = image_dimensions(item)
          return RowItem.new(width, height, nil, item.source)
        end

        measure_text_item(item, size)
      end

      def measure_text_item(item, size)
        font_size = item.style.fetch(:size) { size * HEADING_SCALE.fetch(item.tag, 1) }
        style = paragraph_style(item, font_size)
        style[:width] = intrinsic_width(item, font_size, style) unless item.style[:width]
        measure_row_text(item.text, font_size, style)
      end

      def intrinsic_width(item, size, style)
        box = Layout::Box.new(**style, width: nil, available_width: @width)
        layout = @writer.measure_text_blocks([item.text], size:, **style, width: box.width)
        lines = layout.blocks.first.text_layout.lines
        lines.map(&:width).max || box.width
      end

      def measure_row_text(text, size, style)
        layout = @writer.measure_text_blocks([text], size:, **style)
        block = layout.blocks.first
        if block.text_layout.lines.any? { |line| line.width > style[:width] + 1e-9 }
          raise Error, "Text exceeds inline item width"
        end

        RowItem.new(style[:width] + block.horizontal_insets, layout.height, layout, nil)
      end
    end
  end
end
