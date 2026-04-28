# frozen_string_literal: true

require_relative "object_store"
require_relative "page"

module Kumihan
  # Builds a small PDF document directly from PDF objects and content streams.
  class Writer
    PdfObjects = Data.define(:catalog, :pages, :page, :content, :font)

    def initialize
      @page = Page.new
    end

    def text(value, x:, y:, size: 12)
      @page.text(value, x:, y:, size:)
    end

    def line(x1:, y1:, x2:, y2:)
      @page.line(x1:, y1:, x2:, y2:)
    end

    def rect(x:, y:, width:, height:)
      @page.rect(x:, y:, width:, height:)
    end

    def fill_rect(x:, y:, width:, height:)
      @page.fill_rect(x:, y:, width:, height:)
    end

    def line_width(width)
      @page.line_width(width)
    end

    def stroke_color(red:, green:, blue:)
      @page.stroke_color(red:, green:, blue:)
    end

    def fill_color(red:, green:, blue:)
      @page.fill_color(red:, green:, blue:)
    end

    def render
      store = ObjectStore.new
      objects = reserve_objects(store)
      fill_object_bodies(objects)

      store.to_pdf(root: objects.catalog)
    end

    private

    def reserve_objects(store)
      PdfObjects.new(
        catalog: store.add,
        pages: store.add,
        page: store.add,
        content: store.add(@page.content_stream.to_pdf_object),
        font: store.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
      )
    end

    def fill_object_bodies(objects)
      objects.catalog.body = "<< /Type /Catalog /Pages #{objects.pages.reference} >>"
      objects.pages.body = "<< /Type /Pages /Kids [#{objects.page.reference}] /Count 1 >>"
      objects.page.body = @page.to_pdf_object(
        parent: objects.pages,
        content: objects.content,
        font: objects.font
      )
    end
  end
end
