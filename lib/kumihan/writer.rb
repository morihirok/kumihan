# frozen_string_literal: true

require_relative "object_store"
require_relative "page"
require_relative "font/embedded_true_type"
require_relative "layout/text_box"
require_relative "layout/block_layout"
require_relative "layout/paragraph_paginator"
require_relative "layout/table_layout"
require_relative "layout/table_paginator"

module Kumihan
  # Builds a small PDF document directly from PDF objects and content streams.
  class Writer
    PAGE_MARGIN = 72
    PdfObjects = Data.define(:catalog, :pages, :font, :page_entries)
    PageEntry = Data.define(:page, :object, :content)

    def initialize(font_path: nil)
      @font = Font::EmbeddedTrueType.new(font_path) if font_path
      @pages = [Page.new(font: @font)]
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
      paginator = Layout::ParagraphPaginator.new
      pages = paginator.paginate(layout, first_height: available_height(y), page_height: available_height(content_top))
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

    def new_page
      Page.new(font: @font).tap { |page| @pages << page }
    end

    def new_content_page
      new_page
      content_top
    end

    def page_count
      @pages.length
    end

    def render
      store = ObjectStore.new
      objects = reserve_objects(store)
      fill_object_bodies(objects)

      store.to_pdf(root: objects.catalog)
    end

    def measure_table(rows, columns:, size: 12, header: nil)
      raise Error, "Tables require an embedded TrueType font" unless @font

      Layout::TableLayout.new(metrics: @font.metrics, columns:, font_size: size).layout(rows, header:)
    end

    # Returns the table's bottom edge on the current (last) page.
    def draw_table(layout, x:, y:, size: nil)
      validate_layout_size(table_text_layouts(layout), size)
      paginator = Layout::TablePaginator.new(first_height: available_height(y),
                                             continuation_height: available_height(content_top))
      pages = paginator.paginate(layout.rows, header: layout.header)
      draw_page_fragments(pages, top: y) do |page_rows, top|
        draw_table_page(page_rows, x:, top:)
      end
    end

    private

    def table_text_layouts(layout)
      [layout.header, *layout.rows].compact.flat_map { |row| row.cells.map(&:text_layout) }
    end

    def validate_layout_size(text_layouts, size)
      return if size.nil? || text_layouts.all? { |text| text.font_size == size }

      raise Error, "Drawing font size must match the measured layout"
    end

    def content_top
      current_page.height - PAGE_MARGIN
    end

    def available_height(top)
      top - PAGE_MARGIN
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
        draw_cell_box(cell, x: left, y: top - row.height, height: row.height)
        inset = cell.inset
        draw_text_box(cell.text_layout, x: left + inset, y: top - inset - cell.text_layout.font_size)
      end
    end

    def draw_cell_box(cell, x:, y:, height:)
      if cell.background
        current_page.content_stream.fill_rect(x:, y:, width: cell.width, height:, color: cell.background)
      end
      geometry = { x:, y:, width: cell.width, height:, border: cell.border }
      return draw_cell_border(**geometry) unless cell.border_color

      current_page.content_stream.with_stroke_color(cell.border_color) { draw_cell_border(**geometry) }
    end

    def draw_cell_border(x:, y:, width:, height:, border:)
      return rect(x:, y:, width:, height:) if border.nil?
      return if border.zero?

      half = border / 2
      current_page.content_stream.rect(x: x + half, y: y + half, width: width - border,
                                       height: height - border, stroke_width: border)
    end

    def build_block_layout(style, size)
      box_style = style.slice(:margin, :padding, :border)
      text_box = build_text_box(style.except(*box_style.keys), size)
      Layout::BlockLayout.new(text_box, **box_style)
    end

    def draw_block(block, x:, y:)
      draw_block_border(block.border_box, x:, top: y + block.text_layout.font_size) if block.border_box
      draw_text_box(block.text_layout, x: x + block.x_offset, y: y - block.y_offset)
    end

    def draw_block_border(box, x:, top:)
      current_page.content_stream.rect(x: x + box.x_offset, y: top - box.top_offset - box.height,
                                       width: box.width, height: box.height, stroke_width: box.stroke_width)
    end

    def build_text_box(style, size)
      raise Error, "Text boxes require an embedded TrueType font" unless @font

      Layout::TextBox.new(**style, metrics: @font.metrics, font_size: size)
    end

    def draw_text_box(layout, x:, y:)
      layout.lines.each_with_index do |line, index|
        next if line.text.empty?

        text(line.text, x: x + line.x_offset, y: y - (index * layout.line_height), size: layout.font_size)
      end
    end

    def current_page
      @pages.last
    end

    def reserve_objects(store)
      PdfObjects.new(
        catalog: store.add,
        pages: store.add,
        font: add_font(store),
        page_entries: reserve_page_entries(store)
      )
    end

    def add_font(store)
      return @font.add_to(store) if @font

      store.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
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
          font: objects.font
        )
      end
    end
  end
end
