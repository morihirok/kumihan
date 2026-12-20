# frozen_string_literal: true

module Kumihan
  module Css
    # Report-oriented user agent styles. Heading sizes use the parent's font;
    # vertical margins use the element's final font size.
    module Defaults
      HEADING_SIZES = { "h1" => 2.0, "h2" => 1.5, "h3" => 1.17, "h4" => 1.0, "h5" => 0.83, "h6" => 0.67 }.freeze
      MARGINS = { "p" => 1.0, "h1" => 0.67, "h2" => 0.83, "h3" => 1.0,
                  "h4" => 1.33, "h5" => 1.67, "h6" => 2.33 }.freeze

      def self.for(tag, inherited, base_size)
        return { size: inherited.fetch(:size, base_size) * 0.8 } if tag == "small"
        return { bold: true, align: inherited.fetch(:align, "center") } if tag == "th"
        return {} unless HEADING_SIZES.key?(tag)

        { size: inherited.fetch(:size, base_size) * HEADING_SIZES.fetch(tag), bold: true }
      end

      def self.apply_margins(tag, style, base_size)
        return unless MARGINS.key?(tag)

        margin = MARGINS.fetch(tag) * style.fetch(:size, base_size)
        style[:margin_top] ||= margin
        style[:margin_bottom] ||= margin
      end
    end
  end
end
