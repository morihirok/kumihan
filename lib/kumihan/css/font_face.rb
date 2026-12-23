# frozen_string_literal: true

require "strscan"

module Kumihan
  module Css
    # Parse descriptors without splitting semicolons in data URLs.
    class FontFace
      VALUE = /(?:"[^"]*"|'[^']*'|\([^()]*\)|[^;"'()])+/
      NAME = /\A(?:"([^"\\]+)"|'([^'\\]+)'|([[:alpha:]_-][[:alnum:]_ -]*))\z/

      attr_reader :family

      def self.name_of(value)
        match = NAME.match(value)
        match.captures.compact.first.downcase if match
      end

      def initialize(body)
        descriptors = parse(StringScanner.new(body))
        @family = FontFace.name_of(descriptors["font-family"])
        raise Error, "Expected a family in @font-face" unless @family
        raise Error, "Expected src in @font-face" unless descriptors["src"]&.match?(/\A(?:url|local)\(.+\)/i)
      end

      private

      def parse(scanner)
        descriptors = {}
        loop do
          scanner.skip(/[\s;]+/)
          return descriptors if scanner.eos?

          key = scanner.scan(/[a-z-]+/i)
          raise Error, "Invalid @font-face descriptor" unless key && scanner.skip(/\s*:\s*/)

          descriptors[key.downcase] = read_value(scanner)
        end
      end

      def read_value(scanner)
        value = scanner.scan(VALUE).to_s.strip
        raise Error, "Invalid @font-face value" if value.empty? || !(scanner.eos? || scanner.skip(/;/))

        value
      end
    end
  end
end
