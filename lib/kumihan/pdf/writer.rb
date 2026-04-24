# frozen_string_literal: true

module Kumihan
  module Pdf
    # Builds a small PDF document directly from PDF objects and content streams.
    class Writer
      PAGE_WIDTH = 595.28
      PAGE_HEIGHT = 841.89

      def initialize
        @objects = []
        @content_commands = []
      end

      def text(value, x:, y:, size: 12)
        @content_commands << [
          "BT",
          "/F1 #{format_number(size)} Tf",
          "#{format_number(x)} #{format_number(y)} Td",
          "(#{escape_text(value)}) Tj",
          "ET"
        ].join(" ")
      end

      def line(x1:, y1:, x2:, y2:)
        @content_commands << [
          "#{format_number(x1)} #{format_number(y1)} m",
          "#{format_number(x2)} #{format_number(y2)} l",
          "S"
        ].join(" ")
      end

      def rect(x:, y:, width:, height:)
        @content_commands << [
          "#{format_number(x)} #{format_number(y)}",
          "#{format_number(width)} #{format_number(height)} re",
          "S"
        ].join(" ")
      end

      def render
        content_stream = @content_commands.join("\n")
        content = "<< /Length #{content_stream.bytesize} >>\nstream\n#{content_stream}\nendstream"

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

      def escape_text(value)
        value.to_s.gsub(/[\\()]/) { |character| "\\#{character}" }
      end

      def format_number(value)
        return value.to_s if value.is_a?(Integer)

        format("%.2f", value).sub(/\.?0+\z/, "")
      end
    end
  end
end
