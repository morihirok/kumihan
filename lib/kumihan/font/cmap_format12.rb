# frozen_string_literal: true

module Kumihan
  module Font
    # Sequential Unicode ranges, including characters outside the BMP.
    class CmapFormat12
      def initialize(data)
        count = data.unpack1("x12N") if data.bytesize >= 16
        raise Error, "Invalid cmap format 12 length" unless count && data.bytesize == 16 + (12 * count)

        previous = -1
        @groups = Array.new(count) do |index|
          first, last, glyph = data.unpack("N3", offset: 16 + (12 * index))
          validate_range(first, last, glyph, previous)
          previous = last
          [first, last, glyph].freeze
        end.freeze
      end

      def glyph_id(codepoint)
        group = @groups.bsearch { |_, last, _| last >= codepoint }
        return 0 unless group && codepoint >= group.first

        group.last + codepoint - group.first
      end

      private

      def validate_range(first, last, glyph, previous)
        return if first > previous && last.between?(first, 0x10ffff) && glyph + last - first <= 0xffff

        raise Error, "Invalid cmap format 12 group"
      end
    end
  end
end
