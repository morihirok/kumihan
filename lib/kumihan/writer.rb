# frozen_string_literal: true

require_relative "object_store"
require_relative "page"
require_relative "font/embedded_true_type"

module Kumihan
  # Builds a small PDF document directly from PDF objects and content streams.
  class Writer
    PdfObjects = Data.define(:catalog, :pages, :font, :page_entries)
    PageEntry = Data.define(:page, :object, :content)

    def initialize(font_path: nil)
      @font = Font::EmbeddedTrueType.new(font_path) if font_path
      @pages = [Page.new(font: @font)]
    end

    def text(value, x:, y:, size: 12)
      current_page.text(value, x:, y:, size:)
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

    def page_count
      @pages.length
    end

    def render
      store = ObjectStore.new
      objects = reserve_objects(store)
      fill_object_bodies(objects)

      store.to_pdf(root: objects.catalog)
    end

    private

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
