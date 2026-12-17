# frozen_string_literal: true

module Kumihan
  # Converts absolute lengths to PDF points before layout.
  module Length
    UNITS = { "pt" => 1.0, "px" => 0.75, "mm" => 72 / 25.4, "cm" => 72 / 2.54, "in" => 72.0 }.freeze
    ABSOLUTE = /\A([-+]?(?:[0-9]+|[0-9]*\.[0-9]+))(#{Regexp.union(UNITS.keys)})\z/i

    def self.points(value, unitless: false)
      match = ABSOLUTE.match(value.strip) if value.is_a?(String)
      return match[1].to_f * UNITS.fetch(match[2].downcase) if match

      Float(value, exception: false) if unitless
    end
  end
end
