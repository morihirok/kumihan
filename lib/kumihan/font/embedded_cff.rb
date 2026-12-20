# frozen_string_literal: true

require_relative "embedded_true_type"
require_relative "cid_cff"

module Kumihan
  module Font
    # Keep PDF codes distinct for ToUnicode even when characters share a CID.
    class EmbeddedCff < EmbeddedTrueType
      TABLES = (%w[head hhea hmtx cmap maxp post OS/2] + ["CFF "]).freeze

      def initialize(path, subset: true, **)
        raise Error, "CFF embedding requires subset: false" if subset

        super
      end

      private

      def validate_font
        unless @font.scaler_type == 0x4f54544f && TABLES.all? { |tag| @font.table?(tag) } &&
               !@font.table?("fvar") && @font.units_per_em.positive?
          raise Error, "Expected a static CID-keyed CFF1 face"
        end

        validate_embedding
        @cff = CidCff.new(@font.table_data("CFF "), glyph_count: @font.number_of_glyphs)
      end

      def postscript_name
        @cff.name
      end

      def add_program(store)
        data = Zlib::Deflate.deflate(@cff.data)
        store.add(stream(data, entries: "/Subtype /CIDFontType0C /Filter /FlateDecode"))
      end

      def system_info
        registry, ordering, supplement = @cff.ros
        "<< /Registry (#{registry}) /Ordering (#{ordering}) /Supplement #{supplement} >>"
      end

      def add_cid_font(store, program, name)
        descriptor = store.add(font_descriptor(program, name, key: "FontFile3"))
        store.add("<< /Type /Font /Subtype /CIDFontType0 /BaseFont /#{name} " \
                  "/CIDSystemInfo #{system_info} /FontDescriptor #{descriptor.reference}#{widths_entry} >>")
      end

      def widths_entry
        return "" if @glyphs.empty?

        widths = @glyphs.values.map(&:glyph_id).uniq.to_h do |gid|
          [@cff.cid(gid), pdf_units(@font.glyph_width(gid))]
        end
        " /W [#{widths.sort.map { |cid, width| "#{cid} [#{width}]" }.join(" ")}]"
      end

      def encoding(store)
        name = "/Kumihan-#{@name}-H"
        entries = "/Type /CMap /CMapName #{name} /CIDSystemInfo #{system_info}"
        store.add(stream(encoding_map(name), entries:)).reference
      end

      def encoding_map(name)
        <<~CMAP
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          /CIDSystemInfo #{system_info} def
          /CMapName #{name} def
          /CMapType 1 def
          1 begincodespacerange
          <0000> <FFFF>
          endcodespacerange
          #{cid_mappings}
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      def cid_mappings
        @glyphs.values.each_slice(100).map do |entries|
          pairs = entries.map { |glyph| "<#{hex_code(glyph.cid)}> #{@cff.cid(glyph.glyph_id)}" }
          ["#{entries.size} begincidchar", *pairs, "endcidchar"].join("\n")
        end.join("\n")
      end
    end
  end
end
