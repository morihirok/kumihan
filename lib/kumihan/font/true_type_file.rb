# frozen_string_literal: true

module Kumihan
  module Font
    # Reads the table directory and basic metrics from a TrueType/OpenType font file.
    class TrueTypeFile
      Table = Data.define(:tag, :checksum, :offset, :length)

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

      private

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

      def read_uint32(offset)
        @data.byteslice(offset, 4).unpack1("N")
      end
    end
  end
end
