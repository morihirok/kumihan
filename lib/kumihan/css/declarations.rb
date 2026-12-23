# frozen_string_literal: true

require_relative "../length"
require_relative "font_face"
require_relative "policy"

module Kumihan
  module Css
    # Parses the supported subset of inline style declarations.
    class Declarations
      PRINT_DEFAULTS = { "box-shadow" => %w[none], "text-wrap" => %w[normal],
                         "font-style" => %w[normal],
                         "-webkit-font-smoothing" => %w[antialiased auto none subpixel-antialiased],
                         "-webkit-text-size-adjust" => %w[auto none 100%] }.freeze

      ALIASES = { "word-wrap" => "overflow-wrap", "break-inside" => "page-break-inside" }.freeze
      KEYWORDS = { "float" => %w[left right], "position" => %w[relative absolute],
                   "text-transform" => %w[none uppercase lowercase],
                   "table-layout" => %w[fixed auto],
                   "border-collapse" => %w[collapse separate],
                   "vertical-align" => %w[top middle bottom],
                   "box-sizing" => %w[border-box content-box], "right" => %w[0 0px 0pt],
                   "top" => %w[0 0px 0pt] }.freeze
      BROWSER_KEYWORDS = KEYWORDS.merge("text-decoration" => %w[none underline],
                                        "position" => %w[relative absolute fixed],
                                        "overflow" => %w[auto hidden],
                                        "bottom" => %w[0 0px 0pt], "left" => %w[0 0px 0pt]).freeze

      LENGTH_KEYS = { "font-size" => :size, "line-height" => :line_height, "width" => :width,
                      "max-width" => :max_width, "max-height" => :max_height }.freeze
      BREAK_KEYS = { "page-break-inside" => :avoid_break,
                     "page-break-before" => :page_break_before, "page-break-after" => :page_break_after }.freeze
      EDGE_KEYS = %w[top right bottom left].to_h { |side| ["border-#{side}", :"border_#{side}"] }.freeze
      PADDING_KEYS = %w[top right bottom left].to_h { |side| ["padding-#{side}", :"padding_#{side}"] }.freeze
      MARGIN_KEYS = %w[top right bottom left].to_h { |side| ["margin-#{side}", :"margin_#{side}"] }.freeze
      SPACING_KEYS = PADDING_KEYS.merge(MARGIN_KEYS).freeze
      NAMED_COLORS = { "white" => "#fff", "black" => "#000" }.freeze
      EM_PROPERTIES = (PADDING_KEYS.keys + ["border"]).freeze
      Translucent = Data.define(:channels, :alpha) do
        def over(background)
          channels.zip(background).map { |color, base| (color * alpha) + (base * (1 - alpha)) }.freeze
        end
      end

      ViewportWidth = Data.define(:factor)
      PercentageHeight = Data.define(:factor)
      Relative = Data.define(:factor) do
        def points(base)
          base * factor
        end
      end

      class Unsupported < StandardError
      end
      private_constant :Unsupported

      def initialize(policy: Policy.new, zoom: 1, browser: false, footer: false, &font_families)
        @font_families = font_families if browser
        @footer = footer
        @browser = browser
        @keywords = browser ? BROWSER_KEYWORDS : KEYWORDS
        @zoom = zoom
        @policy = policy
      end

      Layers = Data.define(:normal, :important)

      # Never load a stylesheet URL or look up an installed font. The family
      # names only alias the faces already configured by the caller.
      def register_font_face(body)
        return @policy.unsupported("@font-face requires browser defaults") unless @browser

        family = FontFace.new(body).family
        @families = [*@families, family].uniq.freeze
      end

      def parse(source, context: nil)
        result = layers(source, context:)
        result.normal.merge(result.important).freeze
      end

      def layers(source, context: nil, diagnostics: nil, variables: nil)
        source.to_s.split(";").each_with_object(Layers.new({}, {})) do |declaration, result|
          next if declaration.strip.empty?

          property, value = split_declaration(declaration, variables)
          style = layer_for(result, property, value)

          context ? apply_inline(style, property, value, context) : apply(style, property, value)
        rescue Unsupported => e
          message = "#{e.message} (#{property}: #{value})"
          diagnostics ? diagnostics << message : @policy.unsupported(message)
        end.freeze
      end

      def self.snap_border(points)
        return 0 if points.zero?

        # Snap before layout so the inset and painted stroke use the same CSS pixels.
        pixel = Length::UNITS.fetch("px")
        [(points / pixel).floor, 1].max * pixel
      end

      private

      def layer_for(result, property, value)
        important = value.sub!(/\s*!\s*important\z/, "")
        raise Error, "Missing CSS value for #{property}" if value.empty?

        important ? result.important : result.normal
      end

      def split_declaration(declaration, variables)
        property, separator, value = declaration.partition(":").map(&:strip)
        if property.empty? || separator.empty? || value.empty?
          raise Error, "Invalid CSS declaration: #{declaration.strip}"
        end

        key = property.downcase
        [ALIASES.fetch(key, key), (variables ? variables.resolve(value) : value).downcase]
      end

      def apply_inline(style, property, value, context)
        return if context == "a" && property == "text-decoration" && value == "none"

        unless context == "span" && property == "white-space" && value == "nowrap"
          raise Unsupported, "Unsupported CSS on #{context}"
        end

        style[:nowrap] = true
      end

      def apply(style, property, value)
        return style[:nowrap] = true if property == "white-space" && value == "nowrap"
        return style[:color] = text_color(value) if property == "color"
        return style[:bold] = bold_weight(value) if property == "font-weight"

        return apply_text(style, property, value) if %w[word-break overflow-wrap letter-spacing
                                                        font-family].include?(property)

        return apply_keyword(style, property, value) if @keywords.key?(property)

        apply_box(style, property, value)
      end

      def apply_keyword(style, property, value)
        raise Unsupported, "Unsupported #{property}: #{value}" unless @keywords.fetch(property).include?(value)

        style[property.tr("-", "_").to_sym] = value
      end

      def apply_text(style, property, value)
        return resolve_family(value) if property == "font-family"

        if property == "letter-spacing"
          style[:letter_spacing] = letter_spacing(value)
          return
        end

        valid = property == "word-break" ? %w[normal break-all] : %w[normal anywhere break-word]
        raise Unsupported, "Expected #{valid.join(" or ")}" unless valid.include?(value)

        style[property.tr("-", "_").to_sym] = value
      end

      def letter_spacing(value)
        return 0 if value == "normal"
        return spacing("letter-spacing", value) unless value.end_with?("em")

        factor = Float(value.delete_suffix("em"), exception: false)
        raise Unsupported, "Invalid letter spacing" unless factor&.finite?

        Relative.new(factor)
      end

      # The caller supplies the only available family. No system font lookup.
      def resolve_family(value)
        names = value.split(",", -1).map(&:strip)
        fallback = names.pop
        generic = %w[serif sans-serif monospace system-ui].include?(fallback)
        unless generic || available_family?(FontFace.name_of(fallback))
          raise Unsupported, "font-family requires a generic fallback"
        end

        return if names.all? { |name| FontFace.name_of(name) }

        raise Unsupported, "Unsupported font-family list"
      end

      def available_family?(name)
        return false unless name
        return true if @families&.include?(name)

        @font_families&.call&.any? { |family| family.casecmp?(name) }
      end

      def apply_box(style, property, value)
        return apply_dimension(style, property, value) if %w[height border-radius].include?(property)
        return style[:background] = background(value) if %w[background background-color].include?(property)
        return style[:border_color] = css_color(value) if property == "border-color"
        return style[:display] = display_value(value) if property == "display"
        return style[EDGE_KEYS.fetch(property)] = edge_border(value) if EDGE_KEYS.key?(property)

        apply_layout(style, property, value)
      end

      def apply_dimension(style, property, value)
        return style[:height] = :auto if @browser && property == "height" && value == "auto"
        return style[:height] = :full if @browser && property == "height" && value == "100%"

        style[property.tr("-", "_").to_sym] = points(property, value, allow_zero: true)
      end

      def bold_weight(value)
        return true if %w[bold 600 700 800 900].include?(value)
        return false if %w[normal 100 200 300 400 500].include?(value)

        raise Unsupported, "Expected normal or bold font weight"
      end

      def display_value(value)
        return value if @browser && value == "block"
        return value if %w[inline inline-block table-header-group table-row-group].include?(value)

        raise Unsupported, "Unsupported display: #{value}"
      end

      def edge_border(value)
        return [0, "solid", nil].freeze if %w[none 0].include?(value)

        width, pattern, color = border_parts(value.scan(/rgb\([^)]*\)|\S+/))
        points = spacing("border", width)
        points = Declarations.snap_border(points) unless points.is_a?(Relative)
        color = nil if points.is_a?(Numeric) && points.zero? && color == "transparent"
        [points, pattern, color && css_color(color)].freeze
      end

      def border_parts(parts)
        pattern = parts.find { |part| %w[solid double].include?(part) }
        color = parts.find { |part| part.match?(/\A(?:#|rgb\(|(?:black|white|transparent)\z)/) }
        width = parts - [pattern, color]
        unless pattern && width.one? && parts.size == (color ? 3 : 2)
          raise Unsupported, "Expected border width, solid or double and optional color"
        end

        [width.first, pattern, color]
      end

      def background(value)
        return nil if value == "transparent"

        css_color(value)
      end

      def rgb_color(values)
        channels = values.map(&:to_i)
        raise Unsupported, "RGB channels must be 0 to 255" if channels.max > 255

        channels.map { |channel| channel.fdiv(255) }.freeze
      end

      def text_color(value)
        return css_color(value) unless (@browser || @footer) && value.start_with?("rgba(")

        color = translucent_color(value)
        @footer ? color.over([1, 1, 1]) : color
      end

      def css_color(value)
        opaque_color(NAMED_COLORS.fetch(value, value))
      end

      def opaque_color(value)
        case value
        when /\Argb\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*\)\z/
          rgb_color(Regexp.last_match.captures)
        when /\A#[0-9a-f]{3}\z/ then value.scan(/[0-9a-f]/).map { |digit| digit.to_i(16).fdiv(15) }.freeze
        when /\A#[0-9a-f]{6}\z/ then value.scan(/[0-9a-f]{2}/).map { |pair| pair.to_i(16).fdiv(255) }.freeze
        else raise Unsupported, "Expected hex, rgb(), black or white"
        end
      end

      def translucent_color(value)
        match = /\Argba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([\d.]+)\s*\)\z/.match(value)
        alpha = Float(match[4], exception: false) if match
        raise Unsupported, "Invalid RGBA color" unless alpha&.between?(0, 1)

        Translucent.new(rgb_color(match.captures.take(3)), alpha)
      end

      def apply_layout(style, property, value)
        case property
        when *LENGTH_KEYS.keys then style[LENGTH_KEYS.fetch(property)] = length(property, value)
        when "text-align" then style[:align] = alignment(value)
        when *SPACING_KEYS.keys then style[SPACING_KEYS.fetch(property)] = spacing(property, value)
        when "margin", "padding" then expand_spacing(style, property, value)
        when "border", "border-spacing" then apply_border(style, property, value)
        when *BREAK_KEYS.keys then apply_page_break(style, property, value)
        else unsupported_property(property, value)
        end
      end

      def unsupported_property(property, value)
        return if property == "text-decoration" && value == "none"
        return if @browser && PRINT_DEFAULTS[property]&.include?(value)

        raise Unsupported, "Unsupported CSS property: #{property}"
      end

      def apply_border(style, property, value)
        if property == "border"
          edge = edge_border(value)
          EDGE_KEYS.each_value { |key| style[key] = edge }
        else
          gaps = value.split.map { |part| spacing(property, part) }
          raise Unsupported, "Expected one or two border spacings" unless gaps.size.between?(1, 2)

          style[:border_spacing] = [gaps.first, gaps.last].freeze
        end
      end

      def apply_page_break(style, property, value)
        active = property == "page-break-inside" ? "avoid" : "always"
        raise Unsupported, "#{property} must be auto or #{active}" unless ["auto", active].include?(value)

        style[BREAK_KEYS.fetch(property)] = value == active
      end

      def points(property, value, allow_zero: false)
        number = Length.points(value)
        raise Unsupported, "#{property} must be a length in pt, px, mm, cm or in" unless number

        number *= @zoom
        return number if deferred_margin?(property, number)

        check_margin(number) if MARGIN_KEYS.key?(property)

        return number if number.finite? && (allow_zero ? number >= 0 : number.positive?)

        raise Error, "Invalid #{property} length"
      end

      # Fixed positioning may come from a different rule in the cascade.
      def deferred_margin?(property, number)
        (@browser || @footer) && %w[margin-top margin-bottom].include?(property) && number.finite?
      end

      def check_margin(number)
        raise Unsupported, "Negative margins are not supported" if number.finite? && number.negative?
      end

      def em_spacing?(property, value)
        EM_PROPERTIES.include?(property) && value.end_with?("em")
      end

      def auto_margin(property)
        return :auto if %w[margin-left margin-right].include?(property)
        return 0 if @browser

        raise Unsupported, "Vertical auto margins require browser defaults"
      end

      def spacing(property, value)
        return auto_margin(property) if value == "auto" && MARGIN_KEYS.key?(property)
        return relative(value.delete_suffix("em"), 1, allow_zero: true) if em_spacing?(property, value)
        if MARGIN_KEYS.key?(property) && value.end_with?("%")
          return relative(value.delete_suffix("%"), 100, allow_zero: true)
        end

        value == "0" ? 0.0 : points(property, value, allow_zero: true)
      end

      def length(property, value)
        return line_height(value) if property == "line-height"
        if @browser && %w[width max-width].include?(property) && value.end_with?("vw")
          return ViewportWidth.new(relative(value.delete_suffix("vw"), 100).factor)
        end
        return points(property, value) if property == "max-height" || !value.end_with?("%")

        relative(value.delete_suffix("%"), 100)
      end

      def line_height(value)
        return :inherit if value == "inherit"
        return :normal if value == "normal"
        return PercentageHeight.new(relative(value.delete_suffix("%"), 100).factor) if value.end_with?("%")

        explicit_pitch(value)
      end

      def explicit_pitch(value)
        unitless = value.match?(/\A[+]?(?:\d+|\d*\.\d+)\z/)
        height = unitless ? relative(value, 1, allow_zero: true) : points("line-height", value, allow_zero: true)
        raise Unsupported, "Zero line height is not supported" if height.is_a?(Numeric) && height.zero?

        height
      end

      def relative(value, scale, allow_zero: false)
        raise Unsupported, "Invalid relative CSS length" unless value.match?(/\A[+-]?(?:\d+|\d*\.\d+)\z/)

        number = value.to_f / scale
        return 0 if allow_zero && number.zero?
        raise Error, "Relative CSS length must be positive" unless number.positive? && number.finite?

        Relative.new(number)
      end

      def expand_spacing(style, property, value)
        values = value.split
        raise Unsupported, "Expected one to four lengths" unless (1..4).cover?(values.size)

        sides = expand_sides(*values)
        keys = property == "margin" ? MARGIN_KEYS : PADDING_KEYS
        expanded = keys.keys.zip(sides).to_h { |key, side| [keys.fetch(key), spacing(key, side)] }
        style.merge!(expanded)
      end

      def expand_sides(top, right = top, bottom = top, left = right)
        [top, right, bottom, left]
      end

      def alignment(value)
        return value if %w[left center right].include?(value)

        raise Unsupported, "text-align must be left, center, or right"
      end
    end
  end
end
