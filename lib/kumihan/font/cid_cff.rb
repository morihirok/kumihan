# frozen_string_literal: true

module Kumihan
  module Font
    # A bounded cursor for CFF1 INDEX structures and Top DICT operands.
    class CffReader
      def initialize(data, offset = 0)
        @data = data
        @offset = offset
      end

      def uint(size = 1)
        read(size).each_byte.reduce(0) { |value, byte| (value << 8) + byte }
      end

      def index
        count = uint(2)
        return [] if count.zero?

        width = uint
        raise Error, "Invalid CFF offset size" unless width.between?(1, 4)

        offsets = Array.new(count + 1) { uint(width) }
        raise Error, "Invalid CFF start offset" unless offsets.first == 1

        offsets.each_cons(2).map { |left, right| read(right - left) }
      end

      def dictionary
        operands = []
        {}.tap do |result|
          while @offset < @data.bytesize
            byte = uint
            next operands << number(byte) if byte > 21

            result[byte == 12 ? [12, uint] : byte] = operands
            operands = []
          end
        end
      end

      private

      def read(length)
        raise Error, "Invalid CFF bounds" if length.negative? || @offset + length > @data.bytesize

        @data.byteslice(@offset, length).tap { @offset += length }
      end

      def number(byte)
        case byte
        when 28 then read(2).unpack1("s>")
        when 29 then read(4).unpack1("l>")
        when 30 then skip_real
        when 32..246 then byte - 139
        when 247..250 then extended(byte - 247)
        when 251..254 then -extended(byte - 251)
        else raise Error, "Invalid CFF operand"
        end
      end

      def extended(high)
        (high * 256) + uint + 108
      end

      # Real operands occur in unrelated entries such as FontMatrix.
      def skip_real
        loop do
          byte = uint
          return nil if byte.allbits?(15) || byte >= 240
        end
      end
    end

    # CID-keyed OpenType CFF1. The charset maps glyph indices to PDF CIDs.
    class CidCff
      attr_reader :name, :ros, :data

      def initialize(data, glyph_count:)
        @data = data
        reader = header
        @name = identifier(single(reader.index))
        dict = CffReader.new(single(reader.index)).dictionary
        @ros = collection(dict[[12, 30]], reader.index)
        @cids = read_cids(dict, glyph_count)
      end

      def cid(glyph_id)
        @cids.fetch(glyph_id) { raise Error, "Invalid CFF glyph ID" }
      end

      private

      def read_cids(dict, glyph_count)
        count = at(dict[17]).uint(2)
        raise Error, "Invalid CFF glyph count" unless count.positive? && count == glyph_count

        charset(at(dict[15]), count)
      end

      def header
        raise Error, "Expected CFF1" unless @data.getbyte(0) == 1 && @data.getbyte(2).to_i >= 4

        CffReader.new(@data, @data.getbyte(2))
      end

      def single(items)
        raise Error, "Expected one CFF entry" unless items&.size == 1

        items.first
      end

      def at(operands)
        offset = single(operands)
        raise Error, "Invalid CFF offset" unless offset.is_a?(Integer) && offset >= 4

        CffReader.new(@data, offset)
      end

      def identifier(value)
        raise Error, "Invalid CFF identifier" unless value&.match?(/\A[A-Za-z0-9_.-]+\z/)

        value.freeze
      end

      def collection(values, strings)
        raise Error, "Expected a CID-keyed CFF font" unless values&.size == 3 && values.all?(Integer) && values.min >= 0

        registry, ordering, supplement = values
        [string(strings, registry), string(strings, ordering), supplement].freeze
      end

      def string(strings, sid)
        raise Error, "Expected a custom CFF string" if sid < 391

        identifier(strings[sid - 391])
      end

      def charset(reader, count)
        format = reader.uint
        raise Error, "Unsupported CFF charset" unless format <= 2

        ids = [0]
        append_range(ids, reader, format, count) while ids.size < count
        raise Error, "Duplicate CFF CID" unless ids.uniq.size == count

        ids.freeze
      end

      def append_range(ids, reader, format, count)
        first = reader.uint(2)
        extra = reader.uint(format)
        raise Error, "Invalid CFF range" if ids.size + extra >= count || first + extra > 0xffff

        ids.concat((first..(first + extra)).to_a)
      end
    end
  end
end
