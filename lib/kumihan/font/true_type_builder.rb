# frozen_string_literal: true

module Kumihan
  module Font
    # Serializes an sfnt directory and its four-byte-aligned tables.
    class TrueTypeBuilder
      CHECKSUM_TARGET = 0xb1b0afba

      def build(tables)
        header = offset_table(tables.size)
        body = +"".b
        base = header.bytesize + (16 * tables.size)
        tables.sort.each do |tag, bytes|
          header << record(tag, bytes, base, body)
        end
        adjust_checksum(header + body)
      end

      private

      def offset_table(count)
        exponent = count.bit_length - 1
        search_range = 16 << exponent
        [0x00010000, count, search_range, exponent, (16 * count) - search_range].pack("Nn4")
      end

      def record(tag, bytes, base, body)
        offset = base + body.bytesize
        padded = bytes + ("\0" * (-bytes.bytesize % 4))
        if tag == "head"
          @adjustment_offset = offset + 8
          padded[8, 4] = "\0" * 4
        end
        body << padded
        [tag, checksum(padded), offset, bytes.bytesize].pack("a4N3")
      end

      def checksum(bytes)
        bytes.unpack("N*").sum & 0xffffffff
      end

      def adjust_checksum(data)
        # The head directory checksum is calculated with checkSumAdjustment zeroed.
        data[@adjustment_offset, 4] = [CHECKSUM_TARGET - checksum(data)].pack("N")
        data
      end
    end
  end
end
