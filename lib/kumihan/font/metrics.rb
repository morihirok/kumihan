# frozen_string_literal: true

module Kumihan
  module Font
    # Provides layout-friendly font measurements in points.
    class Metrics
      attr_reader :font_file

      def self.load(path, face_index: nil)
        new(TrueTypeFile.new(path, face_index:))
      end

      def initialize(font_file)
        @font_file = font_file
      end

      def units_per_em
        font_file.units_per_em
      end

      def line_height(font_size:, pixel:)
        scale = font_size.fdiv(units_per_em * pixel)
        ascent, descent, gap = font_file.vertical_extents.map { |value| (value * scale).round }
        pixels = ascent - descent + gap
        pixels.positive? ? [pixels * pixel, font_size].max : font_size * 1.2
      end

      def glyph_id_for(character)
        font_file.glyph_id_for(character)
      end

      def inline_baseline(font_size:, line_height:, pixel:)
        scale = font_size.fdiv(units_per_em * pixel)
        ascent, descent = font_file.vertical_extents.map { |value| (value * scale).round }
        leading = (line_height / pixel) - (ascent - descent)
        (ascent + (leading / 2).floor) * pixel
      end

      # Center the font's ascent/descent box within the CSS line box.
      def baseline(font_size:, line_height:)
        ascent, descent = font_file.vertical_extents
        (line_height + scale_to_points(ascent + descent, font_size:)) / 2.0
      end

      def glyph_ids_for(value)
        value.to_s.each_char.map do |character|
          glyph_id_for(character)
        end
      end

      def glyph_width(character)
        font_file.glyph_width_for(character)
      end

      def glyph_widths_for(value)
        value.to_s.each_char.map do |character|
          glyph_width(character)
        end
      end

      def glyph_width_in_points(character, font_size:)
        scale_to_points(glyph_width(character), font_size:)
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
    end
  end
end
