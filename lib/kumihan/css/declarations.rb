# frozen_string_literal: true

module Kumihan
  module Css
    # Parses the supported subset of inline style declarations.
    class Declarations
      LENGTH_KEYS = { "font-size" => :size, "line-height" => :line_height, "width" => :width }.freeze
      BREAK_KEYS = { "page-break-before" => :page_break_before, "page-break-after" => :page_break_after }.freeze

      def parse(source)
        source.to_s.split(";").each_with_object({}) do |declaration, style|
          next if declaration.strip.empty?

          property, value = split_declaration(declaration)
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
        when *LENGTH_KEYS.keys then style[LENGTH_KEYS.fetch(property)] = points(property, value)
        when "text-align" then style[:align] = alignment(value)
        when "margin", "padding" then style[property.to_sym] = spacing(property, value)
        when "border" then style[:border] = border(value)
        when *BREAK_KEYS.keys then apply_page_break(style, property, value)
        else raise Error, "Unsupported CSS property: #{property}"
        end
      end

      def apply_page_break(style, property, value)
        raise Error, "#{property} must be auto or always" unless %w[auto always].include?(value)

        style[BREAK_KEYS.fetch(property)] = value == "always"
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
