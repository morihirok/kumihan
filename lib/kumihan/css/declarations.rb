# frozen_string_literal: true

module Kumihan
  module Css
    # Parses the supported subset of paragraph style declarations.
    class Declarations
      def parse(source)
        source.to_s.split(";").each_with_object({}) do |declaration, style|
          next if declaration.strip.empty?

          property, separator, value = declaration.partition(":").map(&:strip)
          raise Error, "Invalid CSS declaration: #{declaration.strip}" if separator.empty? || value.empty?

          apply(style, property.downcase, value.downcase)
        end.freeze
      end

      private

      def apply(style, property, value)
        case property
        when "font-size" then style[:size] = points(property, value)
        when "line-height" then style[:line_height] = points(property, value)
        when "text-align" then style[:align] = alignment(value)
        else raise Error, "Unsupported CSS property: #{property}"
        end
      end

      def points(property, value)
        number = value[/\A([+]?(?:[0-9]+|[0-9]*\.[0-9]+))pt\z/, 1]&.to_f
        return number if number&.finite? && number.positive?

        raise Error, "#{property} must be a positive length in pt"
      end

      def alignment(value)
        return value if %w[left center right].include?(value)

        raise Error, "text-align must be left, center, or right"
      end
    end
  end
end
