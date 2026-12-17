# frozen_string_literal: true

module Kumihan
  module Font
    # Collects the transitive components of a TrueType composite glyph.
    class GlyphDependencies
      MORE_COMPONENTS = 0x0020
      TRANSFORM_BYTES = { 0 => 0, 0x0008 => 2, 0x0040 => 4, 0x0080 => 8 }.freeze

      def initialize(font)
        @font = font
      end

      def collect(glyph_ids)
        visited = Set.new
        pending = [0, *glyph_ids]
        until pending.empty?
          id = pending.pop
          next unless visited.add?(id)

          pending.concat(components(@font.glyph_data(id)))
        end
        visited
      end

      private

      def components(data)
        return [] if data.empty?
        raise Error, "Truncated TrueType glyph header" if data.bytesize < 10
        return [] unless data.unpack1("s>").negative?

        component_ids(data)
      end

      def component_ids(data)
        ids = []
        offset = 10
        loop do
          flags, id = read_component(data, offset)

          ids << id
          offset += component_size(flags)
          raise Error, "Truncated TrueType glyph arguments" if offset > data.bytesize
          break if flags.nobits?(MORE_COMPONENTS)
        end
        ids
      end

      def read_component(data, offset)
        fields = data.unpack("nn", offset:)
        raise Error, "Truncated TrueType glyph component" unless fields.last

        fields
      end

      def component_size(flags)
        arguments = flags.anybits?(1) ? 4 : 2
        transform = TRANSFORM_BYTES.fetch(flags & 0x00c8) { raise Error, "Invalid TrueType component transform" }
        4 + arguments + transform
      end
    end
  end
end
