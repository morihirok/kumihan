# frozen_string_literal: true

require_relative "length"
require_relative "raster_image"
require_relative "object_store"
require_relative "page"
require_relative "font/embedded_true_type"
require_relative "font/embedded_cff"
require_relative "layout/text_box"
require_relative "layout/page_footer"
require_relative "layout/block_layout"
require_relative "layout/paragraph_paginator"
require_relative "layout/table_layout"
require_relative "layout/table_paginator"

module Kumihan
  # Builds a small PDF document directly from PDF objects and content streams.
  class Writer
    PAGE_MARGIN = 72
    FONT_RESOURCES = { regular: "F1", bold: "F2", italic: "F3" }.freeze
    FONT_OPTIONS = %i[subset missing_glyph bold_font_path italic_font_path font_indices].freeze
    PdfObjects = Data.define(:catalog, :pages, :font, :images, :page_entries)
    PageEntry = Data.define(:page, :object, :content)

    attr_reader :page_width, :page_height

    def initialize(font_path: nil, page_width: Page::WIDTH, page_height: Page::HEIGHT, **options)
      @page_width = page_dimension(page_width)
      @page_height = page_dimension(page_height)
      initialize_margins(**options.except(*FONT_OPTIONS))
      initialize_fonts(font_path, **options.slice(*FONT_OPTIONS))
      @images = {}
      @pages = [build_page]
    end

    def text(value, x:, y:, size: 12)
      current_page.text(value, x:, y:, size:)
    end

    # y is the first baseline, in PDF coordinates.
    def text_box(value, x:, y:, size: 12, **style)
      layout = build_text_box(style, size).layout(value)
      draw_text_box(layout, x:, y:)
      layout
    end

    # x and y are the left edge and first baseline before applying block insets.
    def text_blocks(paragraphs, x:, y:, size: 12, **style)
      layout = measure_text_blocks(paragraphs, size:, **style)
      draw_text_blocks(layout, x:, y:)
      layout
    end

    def measure_text_blocks(paragraphs, size: 12, **style)
      build_block_layout(style, size).layout(paragraphs)
    end

    def draw_text_blocks(layout, x:, y:, size: nil)
      validate_layout_size(layout.blocks.map(&:text_layout), size)
      layout.blocks.each { |block| draw_block(block, x:, y:) }
    end

    # Draws one measured paragraph from its top edge and returns its final bottom edge.
    def draw_paragraph(layout, x:, y:, size: nil)
      text_layouts = layout.blocks.map(&:text_layout)
      validate_layout_size(text_layouts, size)
      font_size = text_layouts.first.font_size
      pages = paragraph_pages(layout, y)
      draw_page_fragments(pages, top: y) do |fragment, top|
        draw_text_blocks(fragment, x:, y: top - font_size)
        top - fragment.height
      end
    end

    # x and y are the table's upper-left corner in PDF coordinates.
    def table(rows, x:, y:, columns:, **style)
      layout = measure_table(rows, columns:, **style)
      draw_table(layout, x:, y:)
      layout
    end

    def line(x1:, y1:, x2:, y2:)
      current_page.line(x1:, y1:, x2:, y2:)
    end

    def rect(x:, y:, width:, height:)
      current_page.rect(x:, y:, width:, height:)
    end

    def fill_rect(x:, y:, width:, height:)
      current_page.fill_rect(x:, y:, width:, height:)
    end

    def line_width(width)
      current_page.line_width(width)
    end

    def stroke_color(red:, green:, blue:)
      current_page.stroke_color(red:, green:, blue:)
    end

    def fill_color(red:, green:, blue:)
      current_page.fill_color(red:, green:, blue:)
    end

    def draw_browser_flow(&)
      first = page_count - 1
      start = current_page.content_stream.command_count
      with_float_state(false, &).tap do
        (first...page_count).each do |index|
          @pages[index].content_stream.order_floats(index == first ? start : 0)
        end
      end
    end

    def with_float_state(floating)
      previous = @floating
      @floating = floating
      yield
    ensure
      @floating = previous
    end

    def draw_empty_box(box, x:, y:, height:)
      total = height + box.inset(:top) + box.inset(:bottom)
      top = row_top(y, total)
      border = box.fragment_border(total)
      paint_box(current_page.content_stream, box, border, x:, top:) if border
      top - total
    end

    def draw_container(box, x:, y:, slice: false)
      start = [page_count - 1, current_page.content_stream.command_count]
      top = y - box.inset(:top)
      # Sliced print boxes only consume vertical padding at the outer ends.
      bottom = slice ? yield(top) : with_box_margins(box) { yield(top) }
      bottom -= box.inset(:bottom)
      bottom = [bottom, @page_margin_bottom].max if slice
      decorate_container(box, start, x:, y:, bottom:)
      bottom
    end

    def draw_print_document(rule, size:, overflow: 0)
      top, right, bottom, left = rule.margins
      width = page_width - left - right
      raise Error, "Page margins leave no usable width" unless width.positive?

      validate_paper(rule)
      initialize_margins(page_margin_top: top, page_margin_bottom: bottom)
      result = yield(left, content_top, width)
      extend_print_area(overflow) if overflow.positive?
      draw_footers(rule, size) unless rule.footers.empty?
      result
    end

    def new_page
      build_page.tap { |page| @pages << page }
    end

    def new_content_page
      new_page
      content_top
    end

    def page_count
      @pages.length
    end

    # Trial layout shares resource caches but never appends to the document pages.
    def trial_height
      pages = @pages
      @pages = [build_page]
      bottom = yield(content_top)
      content_top - bottom if page_count == 1
    ensure
      @pages = pages
    end

    def needs_fresh_page?(y, &)
      height = trial_height(&)
      height && height > available_height(y) + 1e-9
    end

    def content_top
      current_page.height - @page_margin_top
    end

    def render
      store = ObjectStore.new
      objects = reserve_objects(store)
      fill_object_bodies(objects)

      store.to_pdf(root: objects.catalog)
    end

    def image_resource(source)
      @images[source] ||= RasterImage.new(yield)
    end

    def row_top(y, height)
      return y if height <= available_height(y) + 1e-9
      raise Error, "Inline row exceeds page height" if height > available_height(content_top) + 1e-9

      new_content_page
    end

    def draw_image(source, x:, y:, width:, height:)
      if height > available_height(y)
        raise Error, "Image exceeds page height" if height > available_height(content_top)

        y = new_content_page
      end
      name = "Im#{@images.keys.index(source) + 1}"
      current_page.content_stream.image(name, x:, y: y - height, width:, height:)
      y - height
    end

    def natural_line_height(size, pixel:)
      @font_metrics[:regular]&.line_height(font_size: size, pixel:)
    end

    def inline_baseline(font_size:, line_height:, pixel:)
      @font_metrics.fetch(:regular).inline_baseline(font_size:, line_height:, pixel:)
    end

    def font_families
      @font_metrics[:regular]&.font_file&.family_names || []
    end

    def minimum_cell_width(cell, size:)
      insets = Layout::TableLayout.insets(cell)
      box = Layout::TextBox.new(metrics: @font_metrics, width: Float::MAX,
                                font_size: cell.font_size || size, **cell.text_style)
      box.minimum_width(cell.text) + insets[:left] + insets[:right]
    end

    def measure_table(rows, columns:, size: 12, spacing: [0, 0], **)
      raise Error, "Tables require an embedded TrueType font" unless @font

      table = Layout::TableLayout.new(metrics: @font_metrics, columns:, font_size: size, spacing:)
      table.layout(rows, **)
    end

    # Returns the table's bottom edge on the current (last) page.
    def draw_table(layout, x:, y:, size: nil, end_inset: 0)
      validate_layout_size(table_text_layouts(layout), size)
      pages = table_pages(layout, y, end_inset)
      draw_page_fragments(pages, top: y) do |page_rows, top|
        draw_table_page(page_rows, x:, top: top - layout.top_gap)
      end
    end

    private

    def initialize_fonts(font_path, bold_font_path: nil, italic_font_path: nil, font_indices: {}, **embedding)
      raise Error, "Font variants require a regular TrueType font" if !font_path && (bold_font_path || italic_font_path)

      paths = { regular: font_path, bold: bold_font_path, italic: italic_font_path }.compact
      @fonts = load_fonts(paths, font_indices, embedding)
      @font = @fonts[:regular]
      @font_metrics = @fonts.transform_values(&:metrics).freeze
    end

    def load_fonts(paths, indices, options)
      unless indices.is_a?(Hash) && (indices.keys - paths.keys).empty?
        raise Error, "Font indices require matching font paths"
      end

      paths.to_h do |face, path|
        type = indices.key?(face) ? Font::EmbeddedCff : Font::EmbeddedTrueType
        [face, type.new(path, face_index: indices[face], **options)]
      end
    end

    def with_box_margins(box)
      top = @page_margin_top
      bottom = @page_margin_bottom
      @page_margin_top += box.inset(:top)
      @page_margin_bottom += box.inset(:bottom)
      raise Error, "Div leaves no usable page height" unless available_height(content_top).positive?

      yield
    ensure
      @page_margin_top = top
      @page_margin_bottom = bottom
    end

    def decorate_container(box, start, x:, y:, bottom:)
      first, marker = start
      (first...page_count).each do |index|
        top = index == first ? y : content_top
        base = index == page_count - 1 ? bottom : @page_margin_bottom
        border = box.fragment_border(top - base)
        next unless border

        stream = @pages[index].content_stream
        stream.insert_before(index == first ? marker : 0) { paint_box(stream, box, border, x:, top:) }
      end
    end

    def validate_paper(rule)
      return unless rule.paper == :a4 && [page_width, page_height] != [Page::WIDTH, Page::HEIGHT]

      raise Error, "CSS page size conflicts with configured paper"
    end

    # Fixed offsets are relative to the first page, not the last body page.
    def extend_print_area(overflow)
      pages = overflow.fdiv(available_height(content_top))
      raise Error, "Fixed box extends too far beyond the page" if pages > 100

      new_page while page_count < 1 + pages.ceil
    end

    def draw_footers(rule, size)
      raise Error, "Page footers require an embedded TrueType font" unless @font

      footer = Layout::PageFooter.new(rule, metrics: @font.metrics, width: page_width, size:)
      @pages.each_with_index do |page, index|
        draw = -> { footer.draw(page, index + 1, page_count) }
        page.content_stream.command_count.zero? ? draw.call : page.content_stream.insert_before(0, &draw)
      end
    end

    def initialize_margins(page_margin_top: PAGE_MARGIN, page_margin_bottom: PAGE_MARGIN)
      @page_margin_top = page_margin(page_margin_top)
      @page_margin_bottom = page_margin(page_margin_bottom)
      raise Error, "Page margins leave no usable height" if @page_margin_top + @page_margin_bottom >= @page_height
    end

    def build_page
      Page.new(width: @page_width, height: @page_height, font: @font)
    end

    def page_dimension(value)
      dimension = Length.points(value, unitless: true)
      return dimension if dimension&.finite? && dimension.positive?

      raise Error, "Page dimensions must be positive finite lengths"
    end

    def table_text_layouts(layout)
      [layout.header, *layout.rows, layout.footer].compact.flat_map(&:cells).flat_map do |cell|
        cell.nested_table? ? table_text_layouts(cell.text_layout) : cell.text_layout
      end
    end

    def validate_layout_size(text_layouts, size)
      return if size.nil? || text_layouts.all? { |text| text.font_size == size }

      raise Error, "Drawing font size must match the measured layout"
    end

    def available_height(top)
      top - @page_margin_bottom
    end

    def page_margin(value)
      margin = Length.points(value, unitless: true)
      return margin if margin&.finite? && !margin.negative?

      raise Error, "Page margins must be nonnegative finite lengths"
    end

    def table_pages(layout, y, end_inset)
      paginator = Layout::TablePaginator.new(end_inset:, first_height: available_height(y) - layout.top_gap,
                                             continuation_height: available_height(content_top) - layout.top_gap)
      pages = paginator.paginate(layout.rows, header: layout.header, repeat_header: layout.repeat_header,
                                              footer: layout.footer)
      pages.map { |page| expand_groups(page) }
    end

    def expand_groups(page)
      page.flat_map { |row| row.is_a?(Layout::TableLayout::RowGroup) ? row.rows : row }
    end

    def paragraph_pages(layout, y)
      Layout::ParagraphPaginator.new.paginate(
        layout, first_height: available_height(y), page_height: available_height(content_top),
                move_whole: current_page.content_stream.command_count.positive?
      )
    end

    def draw_page_fragments(fragments, top:)
      fragments.each_with_index do |fragment, index|
        top = new_content_page if index.positive?
        top = yield(fragment, top) if fragment
      end
      top
    end

    def draw_table_page(rows, x:, top:)
      rows.each do |row|
        draw_table_row(row, x:, top:)
        top -= row.height
      end
      top
    end

    def draw_table_row(row, x:, top:)
      row.cells.each do |cell|
        left = x + cell.x_offset
        height = cell.span_height || row.box_height
        draw_cell_box(cell, x: left, y: top - height, height:)
        offset = (height - cell.intrinsic_height) * { "top" => 0, "middle" => 0.5, "bottom" => 1 }.fetch(cell.valign)
        draw_cell_content(cell, x: left, top: top - offset)
      end
    end

    def draw_cell_box(cell, x:, y:, height:)
      geometry = { x:, y:, width: cell.width, height: }
      fill_background(geometry, cell.background)
      return draw_edges(cell.edges, geometry, cell.border_color, cell.border) unless cell.edges.empty?

      draw_uniform_cell_border(geometry.merge(border: cell.border), cell.border_color)
    end

    def draw_cell_content(cell, x:, top:)
      x += cell.insets[:left]
      top -= cell.insets[:top]
      content = cell.text_layout
      return draw_text_box(content, x:, y: top - content.font_size) unless cell.nested_table?

      draw_nested_table(content, x:, top:)
    end

    def draw_nested_table(table, x:, top:)
      rows = expand_groups([table.header, *table.rows, table.footer].compact)
      draw_table_page(rows, x:, top: top - table.top_gap)
    end

    def draw_uniform_cell_border(geometry, color)
      return draw_cell_border(**geometry) unless color

      current_page.content_stream.with_stroke_color(color) { draw_cell_border(**geometry) }
    end

    def draw_edges(edges, geometry, border_color, border = nil, stream: current_page.content_stream)
      %i[top right bottom left].each do |side|
        width, pattern, color = edges.fetch(:"border_#{side}", [border || 0, "solid"])
        next if width.zero?

        draw_edge(stream, side, geometry, [width, pattern, color || border_color || [0, 0, 0]])
      end
    end

    def draw_edge(stream, side, geometry, edge)
      width, pattern, color = edge
      stripe = pattern == "double" ? width.fdiv(3) : width
      offsets = pattern == "double" ? [0, width - stripe] : [0]
      offsets.each do |offset|
        box = edge_rectangle(side, geometry, offset, stripe)
        stream.fill_rect(**box, color:)
      end
    end

    def edge_rectangle(side, geometry, offset, stripe)
      x, y, width, height = geometry.values_at(:x, :y, :width, :height)
      case side
      when :top then { x:, y: y + height - offset - stripe, width:, height: stripe }
      when :right then { x: x + width - offset - stripe, y:, width: stripe, height: }
      when :bottom then { x:, y: y + offset, width:, height: stripe }
      when :left then { x: x + offset, y:, width: stripe, height: }
      end
    end

    def draw_cell_border(x:, y:, width:, height:, border:)
      return rect(x:, y:, width:, height:) if border.nil?
      return if border.zero?

      half = border / 2
      current_page.content_stream.rect(x: x + half, y: y + half, width: width - border,
                                       height: height - border, stroke_width: border)
    end

    def build_block_layout(style, size)
      box_style = style.slice(*Layout::BlockLayout::STYLE_KEYS)
      text_box = build_text_box(style.except(*box_style.keys), size)
      Layout::BlockLayout.new(text_box, **box_style)
    end

    def draw_block(block, x:, y:)
      draw_block_box(block, x:, top: y + block.text_layout.font_size) if block.border_box
      draw_text_box(block.text_layout, x: x + block.x_offset, y: y - block.y_offset)
    end

    def draw_block_box(block, x:, top:)
      paint_box(current_page.content_stream, block, block.border_box, x:, top:)
    end

    def paint_box(stream, block, box, x:, top:)
      geometry = box.geometry(x:, top:)
      stream.fill_rect(**geometry, color: block.background) if block.background
      return draw_edges(block.edges, geometry, block.border_color, stream:) unless block.edges.empty?
      return unless box.stroke_width.positive?

      draw_uniform_block_border(stream, geometry, box.stroke_width, block.border_color)
    end

    def fill_background(geometry, color)
      current_page.content_stream.fill_rect(**geometry, color:) if color
    end

    def draw_uniform_block_border(stream, geometry, width, color)
      return stream.rect(**geometry, stroke_width: width) unless color

      stream.with_stroke_color(color) { stream.rect(**geometry, stroke_width: width) }
    end

    def build_text_box(style, size)
      raise Error, "Text boxes require an embedded TrueType font" unless @font

      Layout::TextBox.new(**style, metrics: @font_metrics, font_size: size)
    end

    def draw_text_box(layout, x:, y:)
      layout.lines.each do |line|
        baseline = y - layout.baseline_offset(line)
        draw_text_line(line, x: x + line.x_offset, y: baseline) unless line.text.empty?
        y -= layout.advance(line)
      end
    end

    def draw_text_line(line, x:, y:)
      line.segments.each do |segment|
        draw_segment(segment, x:, y:)
        x += segment.width
      end
    end

    def draw_segment(segment, x:, y:)
      if segment.is_a?(Layout::InlineImage)
        return draw_image(segment.source, x:, y: y + segment.size, width: segment.width, height: segment.size)
      end

      draw_text_segment(segment, x:, y:)
    end

    def draw_text_segment(segment, x:, y:)
      stream = current_page.content_stream
      face = @fonts.key?(segment.face) ? segment.face : :regular
      hex = @fonts.fetch(face).encode(segment.text)
      stream.encoded_text(hex, x:, y:, size: segment.size, font: FONT_RESOURCES.fetch(face),
                               underline: segment.underline_width,
                               spacing: segment.spacing, color: segment.color, floating: @floating,
                               synthetic: segment.face == :bold && face == :regular)
    end

    def current_page
      @pages.last
    end

    def reserve_objects(store)
      PdfObjects.new(
        catalog: store.add,
        pages: store.add,
        font: add_font(store),
        images: @images.values.map { |image| image.add_to(store) },
        page_entries: reserve_page_entries(store)
      )
    end

    def add_font(store)
      return embedded_font_resources(store) if @font

      store.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    end

    def embedded_font_resources(store)
      @fonts.to_h { |face, font| [FONT_RESOURCES.fetch(face), font.add_to(store)] }
    end

    def reserve_page_entries(store)
      @pages.map do |page|
        PageEntry.new(
          page:,
          object: store.add,
          content: store.add(page.content_stream.to_pdf_object)
        )
      end
    end

    def fill_object_bodies(objects)
      objects.catalog.body = "<< /Type /Catalog /Pages #{objects.pages.reference} >>"
      objects.pages.body = pages_object_body(objects)
      fill_page_object_bodies(objects)
    end

    def pages_object_body(objects)
      kids = objects.page_entries.map { |entry| entry.object.reference }.join(" ")

      "<< /Type /Pages /Kids [#{kids}] /Count #{objects.page_entries.length} >>"
    end

    def fill_page_object_bodies(objects)
      objects.page_entries.each do |entry|
        entry.object.body = entry.page.to_pdf_object(
          parent: objects.pages,
          content: entry.content,
          images: objects.images,
          font: objects.font
        )
      end
    end
  end
end
