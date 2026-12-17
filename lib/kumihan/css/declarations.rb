# frozen_string_literal: true

require_relative "policy"

module Kumihan
  module Css
    # Parses the supported subset of inline style declarations.
    class Declarations
      LENGTH_KEYS = { "font-size" => :size, "line-height" => :line_height, "width" => :width }.freeze
      BREAK_KEYS = { "page-break-before" => :page_break_before, "page-break-after" => :page_break_after }.freeze
      EDGE_KEYS = %w[top right bottom left].to_h { |side| ["border-#{side}", :"border_#{side}"] }.freeze
      PADDING_KEYS = %w[top right bottom left].to_h { |side| ["padding-#{side}", :"padding_#{side}"] }.freeze
      SPACING_KEYS = PADDING_KEYS.merge("margin" => :margin, "margin-top" => :margin_top,
                                        "margin-bottom" => :margin_bottom, "padding" => :padding).freeze
      POINTS_PER_UNIT = { "pt" => 1.0, "px" => 0.75 }.freeze
      class Unsupported < StandardError
      end
      private_constant :Unsupported

      def initialize(policy: Policy.new)
        @policy = policy
      end

      Layers = Data.define(:normal, :important)

      def parse(source, context: nil)
        result = layers(source, context:)
        result.normal.merge(result.important).freeze
      end

      def layers(source, context: nil)
        source.to_s.split(";").each_with_object(Layers.new({}, {})) do |declaration, result|
          next if declaration.strip.empty?

          property, value = split_declaration(declaration)
          style = layer_for(result, property, value)

          context ? apply_inline(style, property, value, context) : apply(style, property, value)
        rescue Unsupported => e
          @policy.unsupported("#{e.message} (#{property}: #{value})")
        end.freeze
      end

      private

      def layer_for(result, property, value)
        important = value.sub!(/\s*!\s*important\z/, "")
        raise Error, "Missing CSS value for #{property}" if value.empty?

        important ? result.important : result.normal
      end

      def split_declaration(declaration)
        property, separator, value = declaration.partition(":").map(&:strip)
        if property.empty? || separator.empty? || value.empty?
          raise Error, "Invalid CSS declaration: #{declaration.strip}"
        end

        [property.downcase, value.downcase]
      end

      def apply_inline(style, property, value, context)
        unless context == "span" && property == "white-space" && value == "nowrap"
          raise Unsupported, "Unsupported CSS on #{context}"
        end

        style[:nowrap] = true
      end

      def apply(style, property, value)
        return style[:color] = hex_color(value) if property == "color"
        return style[:bold] = bold_weight(value) if property == "font-weight"

        apply_box(style, property, value)
      end

      def apply_box(style, property, value)
        return style[:background] = background(value) if %w[background background-color].include?(property)
        return style[:border_color] = hex_color(value) if property == "border-color"
        return style[:display] = header_display(value) if property == "display"
        return style[EDGE_KEYS.fetch(property)] = edge_border(value) if EDGE_KEYS.key?(property)

        apply_layout(style, property, value)
      end

      def bold_weight(value)
        return true if %w[bold 700].include?(value)
        return false if %w[normal 400].include?(value)

        raise Unsupported, "Expected normal or bold font weight"
      end

      def header_display(value)
        return value if %w[table-header-group table-row-group].include?(value)

        raise Unsupported, "display must be table-header-group or table-row-group"
      end

      def edge_border(value)
        return [0, "solid"].freeze if value == "none"

        width, pattern, color, extra = value.split
        unless %w[solid double].include?(pattern) && !extra
          raise Unsupported,
                "Cell edge border must be none or a pt width followed by solid or double and optional hex color"
        end

        [spacing("border", width), pattern, color && hex_color(color)].freeze
      end

      def background(value)
        return nil if value == "transparent"

        hex_color(value)
      end

      def hex_color(value)
        case value
        when /\A#[0-9a-f]{3}\z/ then value.delete_prefix("#").chars.map { |digit| digit.to_i(16).fdiv(15) }.freeze
        when /\A#[0-9a-f]{6}\z/ then value.scan(/[0-9a-f]{2}/).map { |pair| pair.to_i(16).fdiv(255) }.freeze
        else raise Unsupported, "Color must be #RGB or #RRGGBB"
        end
      end

      def apply_layout(style, property, value)
        case property
        when *LENGTH_KEYS.keys then style[LENGTH_KEYS.fetch(property)] = points(property, value)
        when "text-align" then style[:align] = alignment(value)
        when *SPACING_KEYS.keys then style[SPACING_KEYS.fetch(property)] = spacing(property, value)
        when "border" then style[:border] = border(value)
        when *BREAK_KEYS.keys then apply_page_break(style, property, value)
        else raise Unsupported, "Unsupported CSS property: #{property}"
        end
      end

      def apply_page_break(style, property, value)
        raise Unsupported, "#{property} must be auto or always" unless %w[auto always].include?(value)

        style[BREAK_KEYS.fetch(property)] = value == "always"
      end

      def points(property, value, allow_zero: false)
        match = /\A([-+]?(?:[0-9]+|[0-9]*\.[0-9]+))(pt|px)\z/.match(value)
        raise Unsupported, "#{property} must be a length in pt or px" unless match

        number = match[1].to_f * POINTS_PER_UNIT.fetch(match[2])
        return number if number.finite? && (allow_zero ? number >= 0 : number.positive?)

        raise Error, "Invalid #{property} length"
      end

      def spacing(property, value)
        value == "0" ? 0.0 : points(property, value, allow_zero: true)
      end

      def border(value)
        return 0.0 if value == "none"

        length, style, extra = value.split
        raise Unsupported, "border must be none or a pt width followed by solid" unless style == "solid" && !extra

        spacing("border", length)
      end

      def alignment(value)
        return value if %w[left center right].include?(value)

        raise Unsupported, "text-align must be left, center, or right"
      end
    end
  end
end
