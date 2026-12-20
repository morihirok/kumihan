# frozen_string_literal: true

require "strscan"
require_relative "declarations"
require_relative "selector"

module Kumihan
  module Css
    # Resolves matching rules by importance, specificity and source order.
    class Stylesheet
      Rule = Data.define(:selector, :style)
      SCREEN_ONLY = /@media\s+(?:only\s+)?screen(?:\s+and\s+\([^,{};()]+\))*\s*\{/i
      COMMENT_OR_STRING = %r{"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|/\*.*?\*/}m

      def initialize(sources, policy: Policy.new, declarations: Declarations.new(policy:))
        @declarations = declarations
        @policy = policy
        rules = sources.flat_map { |source| parse(source) }
        @rules = rules.sort_by.with_index { |rule, index| [rule.selector.specificity, index] }
      end

      def resolve(element, inline:)
        normal = {}
        important = {}
        @rules.each do |rule|
          next unless rule.selector.match?(element)

          normal.merge!(rule.style.normal)
          important.merge!(rule.style.important)
        end
        local = @declarations.layers(inline)
        normal.merge!(local.normal, important, local.important).freeze
      end

      private

      def parse(source)
        uncommented = source.gsub(COMMENT_OR_STRING) { |token| token.start_with?("/*") ? " " : token }
        scanner = StringScanner.new(uncommented)
        scanner.skip(/\s*@charset\s+"utf-8"\s*;/i)
        rules = []
        loop do
          scanner.skip(/\s+/)
          return rules if scanner.eos?

          next skip_block(scanner) if skip_block_header?(scanner)

          rules.concat(read_rule(scanner))
        end
      end

      def skip_block_header?(scanner)
        return true if scanner.skip(SCREEN_ONLY)
        return false unless scanner.skip(/@page\s*\{/i)

        @policy.unsupported("Unsupported @page rule including page margins and generated content")
        true
      end

      def read_rule(scanner)
        header = scanner.scan(/[^{};]+\{/)
        raise Error, "Expected CSS selectors followed by {" unless header

        body = scanner.scan(/[^{}]*\}/)
        raise Error, "Expected CSS declarations followed by }" unless body

        selectors = parse_selectors(header.delete_suffix("{"))
        return [] if selectors.empty?

        style = @declarations.layers(body.delete_suffix("}"))
        selectors.map { |selector| Rule.new(selector, style) }
      end

      def skip_block(scanner)
        depth = 1
        until depth.zero?
          next if scanner.skip(COMMENT_OR_STRING) || scanner.skip(/[^{}"'\\]+/) || scanner.skip(/\\./m)

          brace = scanner.getch
          raise Error, "Unclosed CSS block" unless %w[{ }].include?(brace)

          depth += brace == "{" ? 1 : -1
        end
      end

      # Commas inside pseudo-class arguments do not start another selector.
      def selector_list(header)
        depth = 0
        selectors = [+""]

        header.each_char do |char|
          depth += 1 if char == "("
          depth -= 1 if char == ")"
          raise Error, "Unbalanced CSS selector" if depth.negative?

          char == "," && depth.zero? ? selectors << +"" : selectors.last << char
        end
        raise Error, "Unbalanced CSS selector" unless depth.zero?

        selectors
      end

      def parse_selectors(header)
        selector_list(header).filter_map do |source|
          if source.include?(":")
            @policy.unsupported("Unsupported CSS pseudo-selector: #{source.strip}")
            next
          end

          Selector.new(source)
        end
      end
    end
  end
end
