# frozen_string_literal: true

module Kumihan
  module Html
    # Measures each row before committing any of its items to a page.
    class Renderer
      RowItem = Data.define(:width, :height, :paint) do
        def draw(x, y)
          paint.call(x, y)
        end
      end

      private

      def draw_pair(pair, x:, y:, size:)
        left = measure_item(pair.left, size)
        right = measure_item(pair.right, size)
        return draw_stacked_pair(left, right, x:, y:) if pair.style[:stacked]
        if pair.style[:adjacent] || pair.style[:both_floating]
          return @writer.with_float_state(true) { draw_sides(left, right, x:, y:, style: pair.style) }
        end

        draw_sides(left, right, x:, y:, style: pair.style)
      end

      def draw_stacked_pair(left, right, x:, y:)
        validate_pair_width(x, [left.width, right.width].max)
        height = left.height + right.height
        top = @writer.row_top(y, height)
        left.draw(x, top)
        right.draw(x + @width - right.width, top - left.height)
        top - height
      end

      def draw_sides(left, right, x:, y:, style:)
        validate_pair_width(x, left.width + right.width)

        height = [left.height, right.height].max
        top = @writer.row_top(y, height)
        left.draw(x, top)
        draw_right(right, x + side_offset(left, right, style), top, style[:floating])
        top - height
      end

      def side_offset(left, right, style)
        style[:adjacent] ? left.width : @width - right.width
      end

      def draw_right(right, offset, top, floating)
        if @browser_defaults && floating
          @writer.with_float_state(true) { right.draw(offset, top) }
        else
          right.draw(offset, top)
        end
      end

      def validate_pair_width(x, width)
        validate_page_width(x, @width, "HTML pair")
        raise Error, "Aligned items exceed layout width" if width > @width + 1e-9
      end

      def column_height(item, box)
        item.style.fetch(:height, 0) + box.inset(:top) + box.inset(:bottom)
      end

      def measure_column(item, size)
        box = container_box(item, 0)
        width = box.width + box.inset(:left) + box.inset(:right)
        height = @writer.trial_height { |top| draw_container(item, x: 0, y: top, size:) }
        raise Error, "Side column exceeds page height" unless height

        height = [height, column_height(item, box)].max

        RowItem.new(width, height, ->(x, y) { draw_container(item, x:, y:, size:) })
      end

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
          item.draw(left, top)
          left += item.width
        end
        top - height
      end

      def row_left(style, x, width)
        offset = Layout::TextBox::ALIGNMENT.fetch(style.fetch(:align, "left"))
        x + ((@width - width) * offset)
      end

      def measure_item(item, size)
        item = resolve_margins(item)
        return measure_column(item, size) if item.is_a?(Parser::Container)

        if item.is_a?(Parser::Image)
          width, height = image_dimensions(item)
          paint = ->(x, y) { @writer.draw_image(item.source, x:, y:, width:, height:) }
          return RowItem.new(width, height, paint)
        end

        measure_text_item(item, size)
      end

      def measure_text_item(item, size)
        font_size = item.style.fetch(:size, size)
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

      def validate_item_width(block, width)
        return unless block.text_layout.lines.any? { |line| line.width > width + 1e-9 }

        raise Error, "Text exceeds inline item width"
      end

      def measure_row_text(text, size, style)
        layout = @writer.measure_text_blocks([text], size:, **style)
        block = layout.blocks.first
        width = style.fetch(:width)
        validate_item_width(block, width)

        paint = ->(x, y) { @writer.draw_paragraph(layout, x:, y:) }
        RowItem.new(width + block.horizontal_insets, layout.height, paint)
      end
    end
  end
end
