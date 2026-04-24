# frozen_string_literal: true

require_relative "content_stream"

module Kumihan
  module Pdf
    # Builds a small PDF document directly from PDF objects and content streams.
    class Writer
      PAGE_WIDTH = 595.28
      PAGE_HEIGHT = 841.89

      def initialize
        @objects = []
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
        content = @content_stream.to_pdf_object

        add_object("<< /Type /Catalog /Pages 2 0 R >>")
        add_object("<< /Type /Pages /Kids [3 0 R] /Count 1 >>")
        add_object(page_object)
        add_object(content)
        add_object("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")

        build_pdf
      end

      private

      def page_object
        [
          "<< /Type /Page",
          "/Parent 2 0 R",
          "/MediaBox [0 0 #{format_number(PAGE_WIDTH)} #{format_number(PAGE_HEIGHT)}]",
          "/Resources << /Font << /F1 5 0 R >> >>",
          "/Contents 4 0 R",
          ">>"
        ].join(" ")
      end

      def add_object(body)
        @objects << body
      end

      def build_pdf
        pdf = +"%PDF-1.4\n"
        offsets = write_objects(pdf)
        xref_offset = pdf.bytesize

        write_xref(pdf, offsets)
        write_trailer(pdf, offsets.length, xref_offset)
        pdf
      end

      def write_objects(pdf)
        offsets = [0]
        @objects.each.with_index(1) do |body, object_number|
          offsets << pdf.bytesize
          pdf << "#{object_number} 0 obj\n#{body}\nendobj\n"
        end

        offsets
      end

      def write_xref(pdf, offsets)
        pdf << "xref\n"
        pdf << "0 #{offsets.length}\n"
        pdf << "0000000000 65535 f \n"

        offsets.drop(1).each do |offset|
          pdf << "#{offset.to_s.rjust(10, "0")} 00000 n \n"
        end
      end

      def write_trailer(pdf, object_count, xref_offset)
        pdf << "trailer\n"
        pdf << "<< /Size #{object_count} /Root 1 0 R >>\n"
        pdf << "startxref\n"
        pdf << "#{xref_offset}\n"
        pdf << "%%EOF\n"
      end

      def format_number(value)
        return value.to_s if value.is_a?(Integer)

        format("%.2f", value).sub(/\.?0+\z/, "")
      end
    end
  end
end
