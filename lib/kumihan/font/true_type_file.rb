# frozen_string_literal: true

require_relative "cmap_format12"

module Kumihan
  module Font
    # Reads the table directory, metrics and glyph records of a TrueType font.
    class TrueTypeFile
      Table = Data.define(:tag, :checksum, :offset, :length)
      CmapFormat4Offsets = Data.define(:end_codes, :start_codes, :id_deltas, :id_range_offsets)

      attr_reader :path, :scaler_type, :tables, :data

      def initialize(path, face_index: nil)
        @path = path
        @data = File.binread(path).freeze
        offset = directory_offset(face_index)
        @scaler_type = read_uint32(offset)
        @tables = read_table_directory(offset)
      end

      def table?(tag)
        @tables.key?(tag)
      end

      def table(tag)
        @tables.fetch(tag)
      end

      def table_data(tag)
        entry = table(tag)

        read_bytes(@data, entry.offset, entry.length, label: "TrueType table #{tag}")
      end

      def units_per_em
        head = table_data("head")

        read_uint16_from(head, 18)
      end

      def family_names
        return [] unless table?("name")

        @family_names ||= read_family_names(table_data("name")).freeze
      end

      def vertical_extents
        @vertical_extents ||= read_bytes(table_data("hhea"), 4, 6).unpack("s>3").freeze
      end

      def number_of_h_metrics
        hhea = table_data("hhea")

        read_uint16_from(hhea, 34)
      end

      def number_of_glyphs
        @number_of_glyphs ||= read_uint16_from(glyph_table_data("maxp"), 4)
      end

      # The extra offset marks the end of the last glyph.
      def glyph_offsets
        @glyph_offsets ||= read_glyph_offsets.freeze
      end

      def glyph_data(glyph_id)
        unless glyph_id.is_a?(Integer) && glyph_id.between?(0, number_of_glyphs - 1)
          raise Error, "Invalid TrueType glyph ID: #{glyph_id.inspect}"
        end

        start = glyph_offsets.fetch(glyph_id)
        length = glyph_offsets.fetch(glyph_id + 1) - start
        read_bytes(glyph_table, start, length, label: "TrueType glyph #{glyph_id}")
      end

      def glyph_width(glyph_id)
        hmtx = table_data("hmtx")
        metric_index = [glyph_id, number_of_h_metrics - 1].min

        read_uint16_from(hmtx, metric_index * 4)
      end

      def glyph_id_for(character)
        codepoint = character_codepoint(character)
        cmap = unicode_cmap_subtable
        return cmap.glyph_id(codepoint) if cmap.is_a?(CmapFormat12)

        segment = cmap_format4_segments(cmap).bsearch { |entry| entry[:end_code] >= codepoint }
        return 0 unless segment && codepoint >= segment[:start_code]

        return glyph_id_with_delta(codepoint, segment) if segment[:id_range_offset].zero?

        glyph_id_from_array(cmap, codepoint, segment)
      end

      def glyph_width_for(character)
        glyph_width(glyph_id_for(character))
      end

      private

      def read_family_names(data)
        count, storage = read_bytes(data, 2, 4).unpack("n2")
        raise Error, "Invalid font name storage offset" if storage < 6 + (count * 12)

        count.times.filter_map do |i|
          record = read_bytes(data, 6 + (i * 12), 12).unpack("n6")
          family_name(data, storage, record)
        end.uniq
      end

      def family_name(data, storage, record)
        platform, encoding, _, id, length, offset = record
        return unless [1, 16].include?(id)
        return unless platform.zero? || (platform == 3 && [0, 1, 10].include?(encoding))

        bytes = read_bytes(data, storage + offset, length)
        bytes.encode(Encoding::UTF_8, Encoding::UTF_16BE).freeze
      rescue EncodingError
        raise Error, "Invalid UTF-16 font family name"
      end

      def glyph_table_data(tag)
        raise Error, "Missing TrueType table #{tag}" unless table?(tag)

        table_data(tag)
      end

      def glyph_table
        @glyph_table ||= glyph_table_data("glyf").freeze
      end

      def read_glyph_offsets
        offsets = loca_entries(number_of_glyphs + 1)
        raise Error, "TrueType loca offsets decrease" if offsets.each_cons(2).any? { |left, right| left > right }
        raise Error, "TrueType loca offset exceeds glyf length" if offsets.last > glyph_table.bytesize

        offsets
      end

      def loca_entries(count)
        loca = glyph_table_data("loca")
        case read_int16_from(glyph_table_data("head"), 50)
        when 0
          # Short entries count two-byte words rather than bytes.
          read_bytes(loca, 0, count * 2, label: "TrueType loca").unpack("n*").map { |entry| entry * 2 }
        when 1
          read_bytes(loca, 0, count * 4, label: "TrueType loca").unpack("N*")
        else
          raise Error, "Invalid TrueType head indexToLocFormat"
        end
      end

      def character_codepoint(character)
        return character if character.is_a?(Integer)

        character.to_s.ord
      end

      def cmap_format4_segments(cmap)
        @cmap_format4_segments ||= read_cmap_format4_segments(cmap)
      end

      def read_cmap_format4_segments(cmap)
        segment_count = read_uint16_from(cmap, 6) / 2
        offsets = cmap_format4_offsets(segment_count)
        segment_count.times.map do |index|
          cmap_format4_segment(cmap, index, offsets)
        end
      end

      def cmap_format4_offsets(segment_count)
        end_codes = 14
        start_codes = end_codes + (segment_count * 2) + 2
        id_deltas = start_codes + (segment_count * 2)
        id_range_offsets = id_deltas + (segment_count * 2)

        CmapFormat4Offsets.new(end_codes:, start_codes:, id_deltas:, id_range_offsets:)
      end

      def cmap_format4_segment(cmap, index, offsets)
        values = cmap_format4_segment_values(cmap, index, offsets)

        {
          end_code: values.fetch(:end_code),
          start_code: values.fetch(:start_code),
          id_delta: values.fetch(:id_delta),
          id_range_offset: values.fetch(:id_range_offset),
          id_range_offset_position: cmap_format4_segment_offset(offsets.id_range_offsets, index)
        }
      end

      def cmap_format4_segment_values(cmap, index, offsets)
        {
          end_code: read_uint16_from(cmap, cmap_format4_segment_offset(offsets.end_codes, index)),
          start_code: read_uint16_from(cmap, cmap_format4_segment_offset(offsets.start_codes, index)),
          id_delta: read_int16_from(cmap, cmap_format4_segment_offset(offsets.id_deltas, index)),
          id_range_offset: read_uint16_from(cmap, cmap_format4_segment_offset(offsets.id_range_offsets, index))
        }
      end

      def cmap_format4_segment_offset(base_offset, index)
        base_offset + (index * 2)
      end

      def unicode_cmap_subtable
        @unicode_cmap_subtable ||= read_unicode_cmap_subtable
      end

      def read_unicode_cmap_subtable
        cmap = table_data("cmap")
        offset = unicode_subtable_offset(cmap)
        if read_uint16_from(cmap, offset) == 12
          return CmapFormat12.new(read_bytes(cmap, offset, read_uint32_from(cmap, offset + 4)))
        end

        read_bytes(cmap, offset, read_uint16_from(cmap, offset + 2), label: "TrueType cmap subtable")
      end

      def unicode_subtable_offset(cmap)
        fallback = nil
        each_unicode_offset(cmap) do |offset|
          case read_uint16_from(cmap, offset)
          when 12 then return offset
          when 4 then fallback ||= offset
          end
        end

        fallback || raise(Error, "No Unicode cmap format 4 or 12 subtable found")
      end

      def each_unicode_offset(cmap)
        read_uint16_from(cmap, 2).times do |index|
          record = 4 + (index * 8)
          yield read_uint32_from(cmap, record + 4) if unicode_cmap_record?(cmap, record)
        end
      end

      def unicode_cmap_record?(cmap, offset)
        platform_id = read_uint16_from(cmap, offset)
        encoding_id = read_uint16_from(cmap, offset + 2)

        platform_id.zero? || (platform_id == 3 && [1, 10].include?(encoding_id))
      end

      def glyph_id_with_delta(codepoint, segment)
        (codepoint + segment[:id_delta]) & 0xffff
      end

      def glyph_id_from_array(cmap, codepoint, segment)
        glyph_offset = segment[:id_range_offset_position] +
                       segment[:id_range_offset] +
                       ((codepoint - segment[:start_code]) * 2)
        glyph_id = read_uint16_from(cmap, glyph_offset)

        return 0 if glyph_id.zero?

        (glyph_id + segment[:id_delta]) & 0xffff
      end

      def directory_offset(index)
        return collection_offset(index) if @data.start_with?("ttcf")
        raise Error, "Face index requires a font collection" unless index.nil?

        0
      end

      def collection_offset(index)
        version = read_uint32(4)
        raise Error, "Unsupported font collection version" unless [0x10000, 0x20000].include?(version)

        count = read_uint32(8)
        raise Error, "Invalid collection face index" unless index.is_a?(Integer) && index.between?(0, count - 1)

        validate_face_offset(read_uint32(12 + (index * 4)), count, version)
      end

      def validate_face_offset(offset, count, version)
        header = 12 + (count * 4) + (version == 0x20000 ? 12 : 0)
        raise Error, "Invalid collection face offset" unless offset.between?(header, @data.bytesize - 12)

        offset
      end

      def read_table_directory(offset)
        table_count = read_uint16(offset + 4)

        # Only the directory moves in a collection. Tables can be shared between faces.
        table_count.times.each_with_object({}) do |index, tables|
          entry = read_table_entry(offset + 12 + (index * 16))
          tables[entry.tag] = entry
        end
      end

      def read_table_entry(offset)
        Table.new(
          tag: read_bytes(@data, offset, 4, label: "TrueType table directory"),
          checksum: read_uint32(offset + 4),
          offset: read_uint32(offset + 8),
          length: read_uint32(offset + 12)
        )
      end

      def read_uint16(offset)
        read_uint16_from(@data, offset)
      end

      def read_uint16_from(data, offset)
        read_bytes(data, offset, 2).unpack1("n")
      end

      def read_int16_from(data, offset)
        read_bytes(data, offset, 2).unpack1("s>")
      end

      def read_uint32(offset)
        read_uint32_from(@data, offset)
      end

      def read_uint32_from(data, offset)
        read_bytes(data, offset, 4).unpack1("N")
      end

      def read_bytes(data, offset, length, label: "TrueType data")
        return data.byteslice(offset, length) if offset >= 0 && offset + length <= data.bytesize

        raise Error, "#{label} read outside bounds (offset #{offset}, length #{length})"
      end
    end
  end
end
