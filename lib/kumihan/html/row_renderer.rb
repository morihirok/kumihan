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
        left, right = measure_pair(pair, size)
        return draw_stacked_pair(left, right, x:, y:) if pair.style[:stacked]
        if pair.style[:adjacent] || pair.style[:both_floating]
          return @writer.with_float_state(true) { draw_sides(left, right, x:, y:, style: pair.style) }
        end

        draw_sides(left, right, x:, y:, style: pair.style)
      end

      def flexible_left?(pair)
        @browser_defaults && !pair.style[:stacked] && !pair.left.style[:width]
      end

      def measure_pair(pair, size)
        # Preserve source order (including font subset registration) for independent columns.
        return [measure_item(pair.left, size), measure_item(pair.right, size)] unless flexible_left?(pair)

        right = measure_item(pair.right, size)
        available = @width - right.width
        raise WidthOverflow, "Aligned items exceed layout width" unless available.positive?

        [measure_item(pair.left, size, available:), right]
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
        raise WidthOverflow, "Aligned items exceed layout width" if width > @width + 1e-9
      end

      def column_height(item, box)
        item.style.fetch(:height, 0) + box.inset(:top) + box.inset(:bottom)
      end

      def measure_column(item, size, available)
        item = sized_column(item, size, available) unless item.style[:width]
        measure_sized_column(item, size)
      end

      def measure_sized_column(item, size)
        box = container_box(item, 0)
        width = box.width + box.inset(:left) + box.inset(:right)
        height = @writer.trial_height { |top| draw_container(item, x: 0, y: top, size:) }
        raise Error, "Side column exceeds page height" unless height

        height = [height, column_height(item, box)].max

        RowItem.new(width, height, ->(x, y) { draw_container(item, x:, y:, size:) })
      end

      def sized_column(item, size, available)
        box = container_box(item, 0)
        limit = content_limit(box, available)
        widths = item.children.map { |child| column_child_width(child, size, limit) }
        style = item.style.except(:box_sizing, :max_width)
        item.with(style: style.merge(width: widths.max || limit))
      end

      def column_child_width(child, size, limit)
        return image_dimensions(child).first if child.is_a?(Parser::Image)
        return wrapped_image_width(child, limit) if child.is_a?(Parser::Container)
        return limit unless child.is_a?(Parser::Paragraph) && !child.style[:width]

        measure_item(child, size, available: limit).width
      end

      # An image-only paragraph keeps its margins, padding and borders as a container.
      def wrapped_image_width(item, limit)
        return limit unless item.children in [Parser::Image => image]

        box = container_box(resolve_margins(item), 0)
        width = item.style[:width] ? box.width : image_dimensions(image).first
        width + box.inset(:left) + box.inset(:right)
      end

      def content_limit(box, available)
        width = [box.width, available - box.inset(:left) - box.inset(:right)].min
        raise WidthOverflow, "No available width for aligned text" unless width.positive?

        width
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
          raise WidthOverflow, "Inline item exceeds layout width" if item.width > @width + 1e-9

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

      def measure_item(item, size, available: @width)
        item = resolve_margins(item)
        return measure_column(item, size, available) if item.is_a?(Parser::Container)

        if item.is_a?(Parser::Image)
          width, height = image_dimensions(item)
          paint = ->(x, y) { @writer.draw_image(item.source, x:, y:, width:, height:) }
          return RowItem.new(width, height, paint)
        end

        measure_text_item(item, size, available)
      end

      def measure_text_item(item, size, available)
        font_size = item.style.fetch(:size, size)
        item = resolve_item_maximum(item)
        style = paragraph_style(item, font_size)
        style[:width] = intrinsic_width(item, font_size, style, available) unless item.style[:width]
        measure_row_text(item.text, font_size, style)
      end

      def resolve_item_maximum(item)
        return item unless item.style[:max_width]

        item.with(style: item.style.merge(max_width: resolve_length(item.style[:max_width], @width)))
      end

      def intrinsic_width(item, size, style, available)
        box = Layout::Box.new(**style, width: nil, available_width: @width)
        limit = content_limit(box, available)
        width = @browser_defaults ? Float::MAX : box.width
        layout = @writer.measure_text_blocks([item.text], size:, **style, width:)
        lines = layout.blocks.first.text_layout.lines
        natural = lines.map(&:width).max || limit
        @browser_defaults ? [natural, limit].min : natural
      end

      def validate_item_width(block, width)
        return unless block.text_layout.lines.any? { |line| line.width > width + 1e-9 }

        raise WidthOverflow, "Text exceeds inline item width"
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
