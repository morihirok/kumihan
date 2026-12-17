# frozen_string_literal: true

require_relative "glyph_dependencies"
require_relative "true_type_builder"

module Kumihan
  module Font
    # Keeps original glyph IDs and horizontal metrics for PDF CIDToGIDMap.
    class TrueTypeSubsetter
      COPY_TABLES = (%w[OS/2 cmap head hhea hmtx maxp name fpgm prep gasp] + ["cvt "]).freeze

      def initialize(font)
        @font = font
      end

      def build(glyph_ids)
        keep = GlyphDependencies.new(@font).collect(glyph_ids)
        tables = copied_tables
        tables["glyf"], tables["loca"] = outlines(keep)
        TrueTypeBuilder.new.build(tables)
      end

      private

      def copied_tables
        tables = COPY_TABLES.select { |tag| @font.table?(tag) }.to_h { |tag| [tag, @font.table_data(tag)] }
        # Version 3 keeps the font metrics but omits the list of glyph names.
        post = @font.table_data("post")
        raise Error, "Truncated TrueType post table" if post.bytesize < 32

        tables["post"] = [0x00030000].pack("N") + post.byteslice(4, 28)
        tables
      end

      def outlines(keep)
        data = +"".b
        offsets = [0]
        @font.number_of_glyphs.times do |id|
          data << @font.glyph_data(id) if keep.include?(id)
          offsets << data.bytesize
        end
        # Some readers require a nonempty glyf table even for whitespace-only text.
        data << "\0" if data.empty?
        [data, encode_offsets(offsets)]
      end

      def encode_offsets(offsets)
        return offsets.pack("N*") if @font.table_data("head").unpack1("n", offset: 50) == 1

        offsets.map { |offset| offset / 2 }.pack("n*")
      end
    end
  end
end
