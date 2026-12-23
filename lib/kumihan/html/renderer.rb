# frozen_string_literal: true

require_relative "parser"
require_relative "margin_collapse"
require_relative "row_renderer"
require_relative "image_source"
require_relative "width_fit"
require_relative "../layout/table_layout"
require_relative "../writer"

module Kumihan
  module Html
    # Maps a parsed report to the existing text and table writer APIs.
    class Renderer
      def self.draw_source(source, writer:, width: nil, **options)
        css = options.slice(:css, :unsupported_css, :on_warning, :html_defaults)
        settings = options.slice(:images, :asset_root, :image_resolver, :zoom, :fit_to_width)
        position = initial_position(writer, options.except(*settings.keys, *css.keys), css[:html_defaults])
        width ||= [450, writer.page_width - position.fetch(:x)].min
        renderer = new(writer, width:, **settings)
        renderer.draw_source(source, parser_options: css, **position)
      end

      def self.initial_position(writer, overrides, defaults)
        top = defaults == :browser ? writer.content_top : [720, writer.content_top].min
        position = { x: 72, y: top }.merge(overrides.compact)
        position.merge(x: page_coordinate(position.fetch(:x), :x, writer.page_width),
                       y: page_coordinate(position.fetch(:y), :y, writer.page_height))
      end

      def self.page_coordinate(value, axis, limit)
        point = Float(value, exception: false)
        return point if point&.finite? && point.between?(0, limit)

        dimension = axis == :x ? "width" : "height"
        raise Error, "HTML #{axis} must be a finite number between 0 and the page #{dimension} (#{limit} pt)"
      end
      private_class_method :initial_position, :page_coordinate

      def initialize(writer, width:, zoom: 1, fit_to_width: false, **sources)
        raise Error, "fit_to_width must be true or false" unless [true, false].include?(fit_to_width)

        @fit_to_width = fit_to_width
        @zoom = Float(zoom, exception: false)
        raise Error, "HTML zoom must be a positive finite number" unless @zoom&.finite? && @zoom.positive?

        @images = ImageSource.new(**sources)
        @writer = writer
        @width = width
      end

      def draw_source(source, parser_options:, **position)
        if @fit_to_width
          silent = parser_options.merge(on_warning: ->(_) {})
          @zoom = WidthFit.zoom(@zoom) do |zoom|
            dup.probe_width(zoom, source, parser_options: silent, **position)
          end
        end
        render_source(source, parser_options:, **position)
      end

      protected

      def probe_width(zoom, source, **)
        @zoom = zoom
        @writer = @writer.dup
        @writer.trial_height { render_source(source, **) }
      end

      private

      def render_source(source, parser_options:, x:, y:, size: 12)
        base = Float(size, exception: false)
        raise Error, "Invalid HTML font size" unless base&.finite? && base.positive?

        scaled = base * @zoom
        @base_size = scaled
        @browser_defaults = parser_options[:html_defaults] == :browser
        parser = Parser.new(base_size: scaled, zoom: @zoom, **parser_options) { @writer.font_families }
        elements = parser.parse(source)
        @page_rule = parser.page_rule
        return draw_flow(elements, x:, y:, size: scaled) unless @page_rule

        draw_print_blocks(elements, scaled, parser.fixed_overflow)
      end

      def draw_print_blocks(elements, scaled, overflow)
        @writer.draw_print_document(@page_rule, size: scaled, overflow:) do |left, top, width|
          @width = width
          draw_flow(elements, x: left, y: top, size: scaled)
        end
      end
      private :draw_print_blocks

      def draw_flow(elements, **position)
        @viewport_width = @width
        return draw(elements, **position) unless @browser_defaults

        blocks = elements.map { |element| MarginCollapse.normalize(element) }
        @writer.draw_browser_flow { draw(blocks, **position) }
      end
      private :draw_flow

      def merge_empty_breaks(elements)
        pending = false
        elements.filter_map do |element|
          if empty_break?(element)
            pending = true
            next
          end
          next element unless pending

          pending = false
          element.with(style: element.style.merge(page_break_before: true))
        end
      end

      def empty_break?(element)
        element.is_a?(Parser::Container) && element.children.empty? &&
          (element.style[:page_break_before] || element.style[:page_break_after]) &&
          !Parser.empty_box?(element.style)
      end

      def draw(elements, x:, y:, size: 12)
        previous = nil
        merge_empty_breaks(elements).each do |element|
          element = resolve_margins(element)
          top = flow_top(previous, element, y)
          block = without_vertical_margins(element)
          top = @writer.new_content_page if move_together?(block, x:, y: top, size:)
          y = draw_element(block, x:, y: top, size:)
          previous = element
        end
        y - bottom_margin(previous)
      end

      protected

      def draw_children(children, box:, **position)
        @width = box.width
        @final_table_rows = children.last.rows if children.last.is_a?(Parser::Table)
        @end_inset = box.inset(:bottom)
        @nested = true
        draw(children, **position)
      end

      private

      def resolve_margins(element)
        margins = element.style.slice(:margin, *Css::Declarations::MARGIN_KEYS.values)
        return element unless margins.values.any?(Parser::Relative)

        resolved = margins.transform_values { |value| resolve_length(value, @width) }
        element.with(style: element.style.merge(resolved))
      end

      def move_together?(element, x:, y:, size:)
        return false if @probing || !element.style[:avoid_break] || y >= @writer.content_top

        @probing = true
        begin
          @writer.needs_fresh_page?(y) { |top| draw_element(element, x:, y: top, size:) }
        ensure
          @probing = false
        end
      end

      def flow_top(previous, current, y)
        margin = current.style.fetch(:margin_top, current.style.fetch(:margin, 0))
        return @writer.new_content_page - margin if previous && forced_break?(previous, current)

        y - [bottom_margin(previous), margin].max
      end

      def bottom_margin(element)
        element ? element.style.fetch(:margin_bottom, element.style.fetch(:margin, 0)) : 0
      end

      # Vertical margins belong to sibling flow, not to each page fragment.
      def without_vertical_margins(element)
        return element unless element.is_a?(Parser::Paragraph) || element.is_a?(Parser::Container)

        element.with(style: element.style.merge(margin_top: 0, margin_bottom: 0))
      end

      def forced_break?(previous, current)
        previous.style[:page_break_after] || current.style[:page_break_before]
      end

      def draw_element(element, x:, y:, size:)
        return draw_pair(element, x:, y:, size:) if element.is_a?(Parser::Pair)
        return draw_row(element, x:, y:, size:) if element.is_a?(Parser::Row)
        return draw_container(element, x:, y:, size:) if element.is_a?(Parser::Container)
        return draw_image(element, x:, y:) if element.is_a?(Parser::Image)
        return draw_table(element, x:, y:, size:) if element.is_a?(Parser::Table)

        draw_paragraph(element, x:, y:, size:)
      end

      def draw_container(element, x:, y:, size:)
        box = container_box(element, x)
        return @writer.draw_empty_box(box, x:, y:, height: element.style.fetch(:height, 0)) if element.children.empty?

        @writer.draw_container(box, x:, y:, slice: @browser_defaults) do |top|
          bottom = dup.draw_children(element.children, x: x + box.inset(:left), y: top, box:, size:)
          height = element.style[:height]
          height ? fixed_column_bottom(element, top - height, bottom) : bottom
        end
      end

      def fixed_column_bottom(element, limit, bottom)
        child = element.children.last
        # Only trailing whitespace may overflow a fixed column without pushing the next row.
        return [bottom, limit].min unless child.is_a?(Parser::Container)

        padding = child.style.fetch(:padding_bottom, child.style.fetch(:padding, 0))
        [bottom + padding, limit].min
      end

      def container_box(element, x)
        style = element.style.except(:width, *Parser::PAGE_BREAK_KEYS)
        style[:max_width] = resolve_length(style[:max_width], @width)
        width = resolve_length(element.style[:width], @width)
        box = Layout::Box.new(width:, available_width: @width, **style)
        validate_container(box, x)
        box
      end

      def validate_container(box, x)
        outer = box.width + box.inset(:left) + box.inset(:right)
        raise WidthOverflow, "Invalid div width" unless box.width.positive? && outer <= @width + 1e-9

        validate_page_width(x, outer, "HTML div")
      end

      def image_dimensions(element)
        image = @writer.image_resource(element.source) { @images.fetch(element.source) }
        max_width = resolve_length(element.style[:max_width], @width)
        max_height = element.style[:max_height]
        width = image_width(element)
        height = element.height unless element.style[:height] == :auto
        image.scaled_size(width, height, zoom: @zoom, max_width:, max_height:)
      end

      def image_width(element)
        # CSS lengths have already been zoomed, unlike HTML pixel attributes.
        resolve_length(element.style[:width], @width)&.fdiv(@zoom) || element.width
      end

      def draw_image(element, x:, y:)
        width, height = image_dimensions(element)
        left = image_left(element, x, width)
        @writer.draw_image(element.source, x: left, y:, width:, height:)
      end

      def image_left(element, x, width)
        raise WidthOverflow, "Image exceeds layout width" if width > @width

        offset = Layout::TextBox::ALIGNMENT.fetch(element.style.fetch(:align, "left").to_s)
        left = x + ((@width - width) * offset)
        validate_page_width(left, width, "Image")
        left
      end

      def draw_paragraph(paragraph, x:, y:, size:)
        font_size = paragraph.style.fetch(:size, size)
        style = paragraph_draw_style(paragraph, font_size, x)
        layout = @writer.measure_text_blocks([paragraph.text], size: font_size, **style)
        validate_paragraph_width(layout.blocks.first, Float(style.fetch(:width)), x)
        @writer.draw_paragraph(layout, x:, y:)
      end

      def paragraph_draw_style(paragraph, font_size, x)
        style = paragraph_style(paragraph, font_size, x:)
        if paragraph.style[:display] == "inline-block" && !paragraph.style[:width]
          style[:width] = intrinsic_width(paragraph, font_size, style, @width)
        end
        style[:list_marker] = true if @browser_defaults && paragraph.tag == "li"
        style
      end

      def paragraph_style(paragraph, font_size, x: nil)
        style = paragraph.style.except(:size, :display, *Parser::PAGE_BREAK_KEYS)
        width = resolve_length(style[:width], @width)
        box = Layout::Box.new(**style, width:, available_width: @width)
        style[:width] = box.width
        style[:word_limit] = word_limit(box, x) if x && width
        style.delete(:box_sizing)
        style[:line_height] = paragraph_pitch(paragraph, font_size)
        style[:available_width] = @width
        style
      end

      def paragraph_pitch(paragraph, size)
        height = paragraph.style[:line_height]
        natural = @browser_defaults || (!@nested && paragraph.tag == "anonymous")
        return line_pitch(height, size) if height || !natural

        natural_line_height(size)
      end

      def natural_line_height(size)
        @writer.natural_line_height(size, pixel: Length::UNITS.fetch("px") * @zoom)
      end

      def word_limit(box, x)
        return if box.decorated?

        [@width, @writer.page_width - x].min - box.inset(:left) - box.inset(:right)
      end

      def validate_paragraph_width(block, width, x)
        actual_width = block.text_layout.lines.map { |line| line.x_offset + line.width }.max || 0
        outer_width = width + block.horizontal_insets
        validate_page_width(x, [outer_width, block.x_offset + actual_width].max, "HTML paragraph")
      end

      def validate_page_width(x, width, label)
        raise WidthOverflow, "#{label} exceeds div width" if (@nested || @fit_to_width) && width > @width + 1e-9

        return if x >= 0 && x + width <= @writer.page_width + 1e-9

        raise WidthOverflow, "#{label} exceeds the page width"
      end

      def draw_table(table, x:, y:, size:)
        layout = table_layout(table, size, @width) { |width| validate_page_width(x, width, "HTML table") }
        top = y - table.style.fetch(:padding_top, 0)
        padding = table.style.fetch(:padding_bottom, 0)
        closing = @browser_defaults && @final_table_rows.equal?(table.rows) ? @end_inset : 0
        @writer.draw_table(layout, x:, y: top, end_inset: padding + closing) - padding
      end

      def table_layout(table, size, container_width)
        spacing = table.style.fetch(:border_spacing, [0, 0])
        gaps = spacing.first * (table.column_widths.size + 1)
        widths, available = resolve_columns(table, gaps, spacing.first, container_width)
        columns = Layout::ColumnWidthResolver.distribute(widths, available)
        yield(columns.sum + gaps)
        measure_table(table, size, columns, spacing, widths)
      end

      def measure_table(table, size, columns, spacing, widths)
        auto_columns = flexible_columns(table, widths)
        separate = table.style.key?(:border_spacing)
        rows = table.rows.map { |row| table_cells(row, size, separate) }
        headers = table.headers.map { |row| table_cells(row, size, separate) }
        @writer.measure_table(rows, columns:, size:, headers:, auto_columns:, spacing:,
                                    repeat_header: table.repeat_header, footer_count: table.footer_count,
                                    row_breaks: table.style[:row_breaks])
      end

      def flexible_columns(table, widths)
        layout = table.style[:table_layout]
        return false if layout == "fixed"

        return @page_rule && widths.all?(&:nil?) unless @browser_defaults || layout

        unspecified_columns(widths)
      end

      def unspecified_columns(widths)
        indices = widths.each_index.select { |index| widths[index].nil? }
        indices if indices.size > 1
      end

      def table_cells(row, size, separate)
        row.map { |cell| table_cell(separate ? separate_cell(cell) : cell, size) }
      end

      def table_cell(cell, size)
        content = cell_content(cell.text, cell.font_size || size)
        Layout::TableLayout::CellText.new(content, cell.align || :left, **cell_options(cell, size))
      end

      def nested_table(table, size)
        measure = lambda do |width|
          layout = table_layout(table, size, width) do |outer|
            raise Error, "Nested table exceeds the cell content width" if outer > width + 1e-9
          end
          top = table.style.fetch(:padding_top, 0)
          height = layout.height + top + table.style.fetch(:padding_bottom, 0)
          layout.with(top_gap: layout.top_gap + top, height:)
        end
        Layout::TableLayout::DeferredContent.new(0, measure)
      end

      def cell_options(cell, size)
        {
          font_size: cell.font_size,
          line_height: cell_line_height(cell, size),
          height: cell.height, colspan: cell.colspan, rowspan: cell.rowspan,
          background: cell.background,
          padding: cell_padding(cell), border: cell.border,
          border_color: cell.border_color,
          valign: cell.valign, text_style: cell.text_style.merge(collapse_spaces: @browser_defaults),
          edges: cell.edges, padding_edges: cell_box_padding(cell)
        }
      end

      def cell_box_padding(cell)
        ending = cell.text_style[:inline_end]
        return cell.padding_edges unless ending

        cell.padding_edges.merge(padding_right: cell.padding_edges.fetch(:padding_right) - ending)
      end

      def cell_content(text, size)
        return nested_table(text, size) if text.is_a?(Parser::Table)
        return cell_flow(text, size) if text.is_a?(Parser::CellFlow)
        return text unless text.is_a?(Layout::InlineText)

        image = sole_block_image(text.lines)
        return block_image(image) if image

        inline_cell_images(text)
      end

      def inline_cell_images(text)
        lines = text.lines.map do |line|
          line.map { |unit| unit.is_a?(Parser::Image) ? cell_image(unit) : unit }.freeze
        end
        Layout::InlineText.new(lines.freeze)
      end

      def cell_flow(flow, size)
        blocks = flow.blocks.map do |block|
          style = block.style
          options = style.slice(:align, :bold, :color, :letter_spacing, :word_break, :overflow_wrap)
          options[:font_size] = style.fetch(:size, size)
          options[:line_height] = paragraph_pitch(block, options[:font_size])
          Layout::CellFlow::Block.new(cell_content(block.text, size), options,
                                      style.fetch(:margin_top, 0), style.fetch(:margin_bottom, 0))
        end
        Layout::CellFlow.new(blocks)
      end

      def sole_block_image(lines)
        return unless lines.one? && lines.first.one?

        image = lines.first.first
        image if image.is_a?(Parser::Image) && image.style[:display] == "block"
      end

      def block_image(image)
        inline = cell_image(image)
        preferred = inline.width
        if image.style[:width].is_a?(Parser::Relative)
          preferred = image_dimensions(image.with(style: image.style.except(:width))).first
        end
        Layout::TableLayout::DeferredContent.new(preferred, inline.method(:block_layout))
      end

      def cell_image(image)
        width, height = image_dimensions(image)
        ratios = image.style.values_at(:width, :max_width).grep(Parser::Relative).map(&:factor)
        Layout::InlineImage.new(image.source, width, height, ratios.min)
      end

      def separate_cell(cell)
        cell.with(padding: cell.padding || (Length::UNITS.fetch("px") * @zoom), border: cell.border || 0)
      end

      def cell_padding(cell)
        cell.padding || (Layout::TableLayout::PADDING * @zoom)
      end

      def cell_line_height(cell, size)
        font_size = cell.font_size || size
        return line_pitch(cell.line_height, font_size) if cell.line_height || !@browser_defaults

        natural_line_height(font_size)
      end

      def line_pitch(value, size)
        return inline_pitch(value, size) if value.is_a?(Parser::InlineHeight)
        return resolve_length(value, size) if value || !@page_rule

        pixel = Length::UNITS.fetch("px") * @zoom
        [size, (size * 1.2 / pixel).round * pixel].max
      end

      def inline_pitch(value, size)
        # Parent and child share a baseline, but either can extend further on each side.
        lines = [[value.parent_size, value.parent_height], [size, value.height]]
        extents = lines.map do |font_size, height|
          line_height = resolve_length(height, font_size)
          pixel = Length::UNITS.fetch("px") * @zoom
          above = @writer.inline_baseline(font_size:, line_height:, pixel:)
          [above, line_height - above]
        end
        extents.transpose.sum(&:max)
      end

      def resolve_columns(table, gaps, gap, container_width)
        width = (resolve_length(table.style[:width], container_width) || container_width) - gaps
        widths = column_hints(table.column_widths, width)
        widths = distribute_percentages(table, widths, width) if @browser_defaults && table.style[:width]
        reserve_spans(table.span_widths, widths, width, gap)
        [widths, width]
      end

      def distribute_percentages(table, widths, width)
        return widths unless table.column_widths.all? { |hint| percentage_column?(hint) }

        total = widths.sum
        return widths if (total - width).abs < 1e-9

        scaled = widths.map { |value| value * width.fdiv(total) }
        return scaled if total < width

        fit_trailing_column(table, widths, width) || scaled
      end

      def fit_trailing_column(table, widths, width)
        return if table.style[:table_layout] == "fixed"

        preceding = widths[0...-1]
        residual = width - preceding.sum
        return unless residual.positive?

        minimum = trailing_minimum(table, widths.size)
        return unless minimum > residual && minimum < width

        factor = (width - minimum).fdiv(preceding.sum)
        preceding.map { |value| value * factor } << minimum
      end

      def trailing_minimum(table, count)
        rows = table.headers + table.rows
        return 0 unless rows.all? { |row| row.size == count && row.last.text.is_a?(String) }

        separate = table.style.key?(:border_spacing)
        rows.map { |row| minimum_width(row.last, separate) }.max || 0
      end

      def minimum_width(cell, separate)
        cell = separate_cell(cell) if separate
        @writer.minimum_cell_width(table_cell(cell, @base_size), size: @base_size)
      end

      def percentage_column?(hint)
        hint = hint.length if hint.is_a?(Parser::ContentWidth) && hint.implicit
        hint.is_a?(Parser::Relative)
      end

      def column_hints(hints, width)
        partial = hints.include?(nil)
        widths = hints.map { |hint| resolve_cell_width(hint, width, partial) }
        return widths unless partial && widths.compact.sum >= width

        hints.map { |hint| resolve_cell_width(hint, width, false) }
      end

      def resolve_cell_width(value, width, partial)
        return resolve_length(value, width) unless value.is_a?(Parser::ContentWidth)

        extra = value.implicit && !partial ? 0 : value.extra
        resolve_length(value.length, width) + extra
      end

      def reserve_spans(spans, widths, width, gap)
        spans.sort_by(&:span).each do |slot|
          target = resolve_cell_width(slot.cell.width, width, widths.include?(nil)) - ((slot.span - 1) * gap)
          Layout::ColumnWidthResolver.reserve_span(widths, slot.column, slot.span, target)
        end
      end

      def resolve_length(value, base)
        return value.factor * @viewport_width if value.is_a?(Css::Declarations::ViewportWidth)

        value.is_a?(Parser::Relative) ? value.points(base) : value
      end
    end
  end
end
