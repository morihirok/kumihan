# frozen_string_literal: true

require "strscan"
require_relative "declarations"

module Kumihan
  module Css
    # A single unqualified print rule with explicit physical margins.
    class PageRule
      SIDES = Declarations::MARGIN_KEYS.values.freeze
      Footer = Data.define(:tokens, :style)
      TEXT = /"[^"\\]*"|'[^'\\]*'/
      attr_reader :margins, :footers, :paper

      def initialize(source, policy:)
        @policy = policy
        @footers = {}
        @paper = nil
        descriptors = source.gsub(/@([\w-]+)\s*\{((?:#{TEXT}|[^{}"'])*)\}/) do
          margin_box(Regexp.last_match(1), Regexp.last_match(2).strip)
          ""
        end
        parse_descriptors(descriptors)
      end

      def explicit_margins?
        @margins.all?(Numeric)
      end

      def font_size(base)
        @size.is_a?(Declarations::Relative) ? @size.points(base) : @size || base
      end

      private

      def parse_descriptors(source)
        source = source.gsub(/(?:\A|(?<=;))\s*size\s*:\s*(a4)\s*(?=;|\z)/i) do
          @paper = :a4
          ""
        end
        style = Declarations.new(policy: @policy).parse(source)
        @policy.filter(style, SIDES + [:size], "@page")
        @margins = style.values_at(*SIDES).freeze
        @size = style[:size]
      end

      def margin_box(name, body)
        return if body.empty?

        match = /\Abottom-(left|center|right)\z/i.match(name)
        scanner = StringScanner.new(body)
        style = +""
        tokens = read_descriptors(scanner, style)
        return @policy.unsupported("Unsupported @page margin box @#{name}") unless match && tokens

        parsed = Declarations.new(policy: @policy, footer: true).parse(style)
        filtered = @policy.filter(parsed, SIDES + %i[size color letter_spacing], "@#{name}")
        @footers[match[1].downcase.to_sym] = Footer.new(tokens, filtered)
      end

      def read_descriptors(scanner, style)
        tokens = nil
        until scanner.eos?
          if scanner.skip(/\s*content\s*:\s*/i)
            tokens = content(scanner)
            return unless tokens
          else
            style << scanner.scan(/[^;]*;?/)
          end
        end
        tokens
      end

      def content(scanner)
        parts = []
        until scanner.eos? || scanner.skip(/;/)
          part = token(scanner)
          return unless part

          parts << part
          scanner.skip(/\s+/)
        end
        parts.freeze unless parts.empty?
      end

      def token(scanner)
        literal = scanner.scan(TEXT)
        return literal[1...-1] if literal
        return unless scanner.skip(/counter\(\s*(pages?)\s*\)/i)

        scanner[1].downcase.to_sym
      end
    end
  end
end
