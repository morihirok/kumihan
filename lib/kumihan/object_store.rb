# frozen_string_literal: true

module Kumihan
  # Represents one numbered PDF object and its indirect reference.
  class PdfObject
    attr_accessor :body
    attr_reader :number

    def initialize(number:, body: nil)
      @number = number
      @body = body
    end

    def reference
      "#{number} 0 R"
    end
  end

  # Stores numbered PDF objects and serializes xref/trailer sections.
  class ObjectStore
    def initialize
      @objects = []
    end

    def add(body = nil)
      PdfObject.new(number: @objects.length + 1, body:).tap do |object|
        @objects << object
      end
    end

    def to_pdf(root:)
      pdf = +"%PDF-1.4\n%\xE2\xE3\xCF\xD3\n".b
      offsets = write_objects(pdf)
      xref_offset = pdf.bytesize

      write_xref(pdf, offsets)
      write_trailer(pdf, root:, xref_offset:)
      pdf
    end

    private

    def write_objects(pdf)
      offsets = [0]
      @objects.each do |object|
        offsets << pdf.bytesize
        pdf << "#{object.number} 0 obj\n" << object.body.to_s.b << "\nendobj\n"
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

    def write_trailer(pdf, root:, xref_offset:)
      pdf << "trailer\n"
      pdf << "<< /Size #{@objects.length + 1} /Root #{root.reference} >>\n"
      pdf << "startxref\n"
      pdf << "#{xref_offset}\n"
      pdf << "%%EOF\n"
    end
  end
end
