# frozen_string_literal: true

module Kumihan
  module Css
    # Parses the supported subset of inline style declarations.
    class Declarations
      def parse(source, only: nil)
        source.to_s.split(";").each_with_object({}) do |declaration, style|
          next if declaration.strip.empty?

          property, value = split_declaration(declaration)
          raise Error, "CSS property not supported here: #{property}" if only && !only.include?(property)

          apply(style, property, value)
        end.freeze
      end

      private

      def split_declaration(declaration)
        property, separator, value = declaration.partition(":").map(&:strip)
        raise Error, "Invalid CSS declaration: #{declaration.strip}" if separator.empty? || value.empty?

        [property.downcase, value.downcase]
      end

      def apply(style, property, value)
        case property
        when "font-size" then style[:size] = points(property, value)
        when "line-height" then style[:line_height] = points(property, value)
        when "text-align" then style[:align] = alignment(value)
        when "width" then style[:width] = points(property, value)
        when "margin", "padding" then style[property.to_sym] = spacing(property, value)
        when "border" then style[:border] = border(value)
        else raise Error, "Unsupported CSS property: #{property}"
        end
      end

      def points(property, value, allow_zero: false)
        number = value[/\A([+]?(?:[0-9]+|[0-9]*\.[0-9]+))pt\z/, 1]&.to_f
        return number if number&.finite? && (allow_zero || number.positive?)

        raise Error, "#{property} must be a #{allow_zero ? "nonnegative" : "positive"} length in pt"
      end

      def spacing(property, value)
        value == "0" ? 0.0 : points(property, value, allow_zero: true)
      end

      def border(value)
        return 0.0 if value == "none"

        length, style, extra = value.split
        raise Error, "border must be none or a pt width followed by solid" unless style == "solid" && !extra

        spacing("border", length)
      end

      def alignment(value)
        return value if %w[left center right].include?(value)

        raise Error, "text-align must be left, center, or right"
      end
    end
  end
end
