# frozen_string_literal: true

require_relative "content_stream"

module Kumihan
  # Represents one A4 portrait page and its drawing commands.
  class Page
    WIDTH = 595.28
    HEIGHT = 841.89

    attr_reader :content_stream, :width, :height

    def initialize(width: WIDTH, height: HEIGHT, font: nil)
      @width = width
      @height = height
      @content_stream = ContentStream.new
      @font = font
    end

    def text(value, x:, y:, size: 12, **style)
      return @content_stream.encoded_text(@font.encode(value), x:, y:, size:, **style) if @font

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

    def to_pdf_object(parent:, content:, font:, images: [])
      [
        "<< /Type /Page",
        "/Parent #{parent.reference}",
        "/MediaBox [0 0 #{format_number(width)} #{format_number(height)}]",
        "/Resources << /Font << #{font_resources(font)} >>#{image_resources(images)} >>",
        "/Contents #{content.reference}",
        ">>"
      ].join(" ")
    end

    private

    def image_resources(images)
      return if images.empty?

      names = images.each_with_index.map { |image, index| "/Im#{index + 1} #{image.reference}" }
      " /XObject << #{names.join(" ")} >>"
    end

    def font_resources(font)
      return "/F1 #{font.reference}" unless font.is_a?(Hash)

      font.map { |name, object| "/#{name} #{object.reference}" }.join(" ")
    end

    def format_number(value)
      return value.to_s if value.is_a?(Integer)

      format("%.2f", value).sub(/\.?0+\z/, "")
    end
  end
end
