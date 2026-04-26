# frozen_string_literal: true

require_relative "content_stream"
require_relative "object_store"

module Kumihan
  # Builds a small PDF document directly from PDF objects and content streams.
  class Writer
    PAGE_WIDTH = 595.28
    PAGE_HEIGHT = 841.89

    def initialize
      @content_stream = ContentStream.new
    end

    def text(value, x:, y:, size: 12)
      @content_stream.text(value, x:, y:, size:)
    end

    def line(x1:, y1:, x2:, y2:)
      @content_stream.line(x1:, y1:, x2:, y2:)
    end

    def rect(x:, y:, width:, height:)
      @content_stream.rect(x:, y:, width:, height:)
    end

    def fill_rect(x:, y:, width:, height:)
      @content_stream.fill_rect(x:, y:, width:, height:)
    end

    def line_width(width)
      @content_stream.line_width(width)
    end

    def stroke_color(red:, green:, blue:)
      @content_stream.stroke_color(red:, green:, blue:)
    end

    def fill_color(red:, green:, blue:)
      @content_stream.fill_color(red:, green:, blue:)
    end

    def render
      object_store = ObjectStore.new
      catalog = object_store.add
      pages = object_store.add
      page = object_store.add
      content = object_store.add(@content_stream.to_pdf_object)
      font = object_store.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")

      catalog.body = "<< /Type /Catalog /Pages #{pages.reference} >>"
      pages.body = "<< /Type /Pages /Kids [#{page.reference}] /Count 1 >>"
      page.body = page_object(parent: pages, content:, font:)

      object_store.to_pdf(root: catalog)
    end

    private

    def page_object(parent:, content:, font:)
      [
        "<< /Type /Page",
        "/Parent #{parent.reference}",
        "/MediaBox [0 0 #{format_number(PAGE_WIDTH)} #{format_number(PAGE_HEIGHT)}]",
        "/Resources << /Font << /F1 #{font.reference} >> >>",
        "/Contents #{content.reference}",
        ">>"
      ].join(" ")
    end

    def format_number(value)
      return value.to_s if value.is_a?(Integer)

      format("%.2f", value).sub(/\.?0+\z/, "")
    end
  end
end
