# frozen_string_literal: true

module Kumihan
  module Font
    # Reads the table directory and basic metrics from a TrueType/OpenType font file.
    class TrueTypeFile
      Table = Data.define(:tag, :checksum, :offset, :length)
      CmapFormat4Offsets = Data.define(:end_codes, :start_codes, :id_deltas, :id_range_offsets)

      attr_reader :path, :scaler_type, :tables

      def initialize(path)
        @path = path
        @data = File.binread(path)
        @scaler_type = read_uint32(0)
        @tables = read_table_directory
      end

      def table?(tag)
        @tables.key?(tag)
      end

      def table(tag)
        @tables.fetch(tag)
      end

      def table_data(tag)
        entry = table(tag)

        @data.byteslice(entry.offset, entry.length)
      end

      def units_per_em
        head = table_data("head")

        read_uint16_from(head, 18)
      end

      def number_of_h_metrics
        hhea = table_data("hhea")

        read_uint16_from(hhea, 34)
      end

      def glyph_width(glyph_id)
        hmtx = table_data("hmtx")
        metric_index = [glyph_id, number_of_h_metrics - 1].min

        read_uint16_from(hmtx, metric_index * 4)
      end

      def glyph_id_for(character)
        codepoint = character_codepoint(character)
        segment = cmap_format4_segments.find do |entry|
          codepoint.between?(entry[:start_code], entry[:end_code])
        end
        return 0 unless segment

        return glyph_id_with_delta(codepoint, segment) if segment[:id_range_offset].zero?

        0
      end

      def glyph_width_for(character)
        glyph_width(glyph_id_for(character))
      end

      def glyph_width_in_points(character, font_size:)
        scale_to_points(glyph_width_for(character), font_size:)
      end

      def string_width(value, font_size:)
        value.to_s.each_char.sum do |character|
          glyph_width_in_points(character, font_size:)
        end
      end

      private

      def scale_to_points(width, font_size:)
        width.to_f / units_per_em * font_size
      end

      def character_codepoint(character)
        return character if character.is_a?(Integer)

        character.to_s.ord
      end

      def cmap_format4_segments
        cmap = unicode_cmap_subtable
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
        {
          end_code: read_uint16_from(cmap, offsets.end_codes + (index * 2)),
          start_code: read_uint16_from(cmap, offsets.start_codes + (index * 2)),
          id_delta: read_int16_from(cmap, offsets.id_deltas + (index * 2)),
          id_range_offset: read_uint16_from(cmap, offsets.id_range_offsets + (index * 2))
        }
      end

      def unicode_cmap_subtable
        cmap = table_data("cmap")
        subtable_offset = unicode_cmap_subtable_offset(cmap)
        subtable = cmap.byteslice(subtable_offset..)

        return subtable if read_uint16_from(subtable, 0) == 4

        raise Error, "Only cmap format 4 is supported"
      end

      def unicode_cmap_subtable_offset(cmap)
        table_count = read_uint16_from(cmap, 2)

        table_count.times do |index|
          record_offset = 4 + (index * 8)
          return read_uint32_from(cmap, record_offset + 4) if unicode_cmap_record?(cmap, record_offset)
        end

        raise Error, "No Unicode cmap subtable found"
      end

      def unicode_cmap_record?(cmap, offset)
        platform_id = read_uint16_from(cmap, offset)
        encoding_id = read_uint16_from(cmap, offset + 2)

        platform_id.zero? || (platform_id == 3 && [1, 10].include?(encoding_id))
      end

      def glyph_id_with_delta(codepoint, segment)
        (codepoint + segment[:id_delta]) & 0xffff
      end

      def read_table_directory
        table_count = read_uint16(4)

        table_count.times.each_with_object({}) do |index, tables|
          entry = read_table_entry(12 + (index * 16))
          tables[entry.tag] = entry
        end
      end

      def read_table_entry(offset)
        Table.new(
          tag: @data.byteslice(offset, 4),
          checksum: read_uint32(offset + 4),
          offset: read_uint32(offset + 8),
          length: read_uint32(offset + 12)
        )
      end

      def read_uint16(offset)
        read_uint16_from(@data, offset)
      end

      def read_uint16_from(data, offset)
        data.byteslice(offset, 2).unpack1("n")
      end

      def read_int16_from(data, offset)
        data.byteslice(offset, 2).unpack1("s>")
      end

      def read_uint32(offset)
        read_uint32_from(@data, offset)
      end

      def read_uint32_from(data, offset)
        data.byteslice(offset, 4).unpack1("N")
      end
    end
  end
end
