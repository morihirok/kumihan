# frozen_string_literal: true

module Kumihan
  module Font
    # Provides layout-friendly font measurements in points.
    class Metrics
      attr_reader :font_file

      def self.load(path)
        new(TrueTypeFile.new(path))
      end

      def initialize(font_file)
        @font_file = font_file
      end

      def units_per_em
        font_file.units_per_em
      end

      def glyph_id_for(character)
        font_file.glyph_id_for(character)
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
