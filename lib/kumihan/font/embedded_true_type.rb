# frozen_string_literal: true

require "zlib"
require_relative "true_type_file"
require_relative "metrics"
require_relative "true_type_subsetter"

module Kumihan
  module Font
    # Writes one document-wide CID font with a distinct PDF code for each Unicode character.
    class EmbeddedTrueType
      MAX_CID = 0xffff
      Glyph = Data.define(:cid, :glyph_id)
      REQUIRED_TABLES = %w[head hhea hmtx cmap maxp loca glyf name post OS/2].freeze

      attr_reader :metrics

      def initialize(path, missing_glyph: :raise, subset: true, face_index: nil)
        raise Error, "Expected :raise or :notdef" unless %i[raise notdef].include?(missing_glyph)

        @missing_glyph = missing_glyph
        @font = TrueTypeFile.new(path, face_index:)
        validate_font
        @subset = subset && @embedding_flags.nobits?(0x0100)
        @name = postscript_name
        @glyphs = {}
        @metrics = Metrics.new(@font)
      rescue SystemCallError, KeyError, ArgumentError, NoMethodError => e
        raise Error, "Cannot load TrueType font: #{e.message}"
      end

      def encode(text)
        utf8 = text.to_s.encode(Encoding::UTF_8)
        raise Error, "Invalid UTF-8 font text" unless utf8.valid_encoding?

        characters = utf8.chars
        register_characters(characters)
        characters.map { |character| hex_code(@glyphs.fetch(character).cid) }.join
      rescue EncodingError => e
        raise Error, "Cannot encode font text: #{e.message}"
      end

      def add_to(store)
        program = add_program(store)
        name = @subset ? "#{subset_tag(program.number)}+#{@name}" : @name
        descendant = add_cid_font(store, program, name)
        unicode = store.add(stream(to_unicode))
        store.add("<< /Type /Font /Subtype /Type0 /BaseFont /#{name} /Encoding #{encoding(store)} " \
                  "/DescendantFonts [#{descendant.reference}] /ToUnicode #{unicode.reference} >>")
      end

      private

      def encoding(_store)
        "/Identity-H"
      end

      def validate_font
        raise Error, "Expected a standalone TrueType font" if @font.data.start_with?("ttcf")

        unless @font.scaler_type == 0x00010000 && REQUIRED_TABLES.all? { |tag| @font.table?(tag) } &&
               !@font.table?("fvar") && @font.units_per_em.positive?
          raise Error, "Expected a standalone, static TrueType font"
        end

        validate_embedding
      end

      def validate_embedding
        @embedding_flags = @font.table_data("OS/2").unpack1("n", offset: 8)
        return if @embedding_flags.nobits?(0x0202)

        raise Error, "TrueType font does not permit outline embedding"
      end

      def postscript_name
        names = @font.table_data("name")
        count, storage = names.unpack("nn", offset: 2)
        count.times do |index|
          platform, _encoding, _language, id, length, offset = names.unpack("n6", offset: 6 + (12 * index))
          next unless id == 6 && [0, 1, 3].include?(platform)

          name = decode_name(names.byteslice(storage + offset, length), platform)
          return name if name.match?(/\A[A-Za-z0-9_.-]+\z/)
        end

        raise Error, "TrueType font has no supported PostScript name"
      end

      def decode_name(bytes, platform)
        return bytes if platform == 1

        bytes.force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8)
      end

      def register_characters(characters)
        missing = characters.uniq.reject { |character| @glyphs.key?(character) }
        raise Error, "Too many characters in the PDF font" if @glyphs.size + missing.size > MAX_CID

        new_glyphs = missing.to_h { |character| [character, lookup_glyph(character)] }
        new_glyphs.each do |character, glyph_id|
          @glyphs[character] = Glyph.new(@glyphs.size + 1, glyph_id)
        end
      end

      def lookup_glyph(character)
        glyph_id = @font.glyph_id_for(character)
        return glyph_id if glyph_id.positive? || @missing_glyph == :notdef

        raise Error, format("TrueType font has no glyph for U+%04X", character.ord)
      end

      def subset_tag(number)
        number.digits(26).reverse.map { |digit| (65 + digit).chr }.join.rjust(6, "A")
      end

      def add_program(store)
        data = @subset ? TrueTypeSubsetter.new(@font).build(@glyphs.values.map(&:glyph_id)) : @font.data
        entries = "/Length1 #{data.bytesize} /Filter /FlateDecode"
        store.add(stream(Zlib::Deflate.deflate(data), entries:))
      end

      def add_cid_font(store, program, name)
        descriptor = store.add(font_descriptor(program, name))
        gid_map = store.add(stream([0, *@glyphs.values.map(&:glyph_id)].pack("n*")))
        store.add("<< /Type /Font /Subtype /CIDFontType2 /BaseFont /#{name} " \
                  "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> " \
                  "/FontDescriptor #{descriptor.reference} /CIDToGIDMap #{gid_map.reference}#{widths_entry} >>")
      end

      def font_descriptor(program, name, key: "FontFile2")
        bbox = @font.table_data("head").unpack("s>4", offset: 36).map { |value| pdf_units(value) }.join(" ")
        ascent, descent = @font.table_data("hhea").unpack("s>2", offset: 4).map { |value| pdf_units(value) }
        angle = @font.table_data("post").unpack1("l>", offset: 4).fdiv(65_536)
        "<< /Type /FontDescriptor /FontName /#{name} /Flags 4 /FontBBox [#{bbox}] " \
          "/ItalicAngle #{angle} /Ascent #{ascent} /Descent #{descent} /CapHeight #{ascent} " \
          "/StemV 80 /#{key} #{program.reference} >>"
      end

      def widths_entry
        return "" if @glyphs.empty?

        widths = @glyphs.values.map { |glyph| pdf_units(@font.glyph_width(glyph.glyph_id)) }
        " /W [1 [#{widths.join(" ")}]]"
      end

      def pdf_units(value)
        (value * 1000.0 / @font.units_per_em).round(3)
      end

      def hex_code(cid)
        format("%04X", cid)
      end

      def to_unicode
        <<~CMAP
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def
          /CMapName /Kumihan-UCS def
          /CMapType 2 def
          1 begincodespacerange
          <0000> <FFFF>
          endcodespacerange
          #{unicode_mappings}
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      def unicode_mappings
        @glyphs.each_slice(100).map do |entries|
          pairs = entries.map do |character, glyph|
            "<#{hex_code(glyph.cid)}> <#{character.encode(Encoding::UTF_16BE).unpack1("H*")}>"
          end
          ["#{entries.size} beginbfchar", *pairs, "endbfchar"].join("\n")
        end.join("\n")
      end

      def stream(bytes, entries: nil)
        dictionary = ["/Length #{bytes.bytesize}", entries].compact.join(" ")
        "<< #{dictionary} >>\nstream\n#{bytes.b}\nendstream".b
      end
    end
  end
end
