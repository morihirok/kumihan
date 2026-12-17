# frozen_string_literal: true

require "strscan"
require_relative "declarations"

module Kumihan
  module Css
    # Resolves simple tag and class selectors, then applies inline declarations.
    class Stylesheet
      Rule = Data.define(:selector, :style)
      COMMENT_OR_STRING = %r{"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|/\*.*?\*/}m

      def initialize(sources, policy: Policy.new)
        @declarations = Declarations.new(policy:)
        rules = sources.flat_map { |source| parse(source) }
        @class_rules, @tag_rules = rules.partition { |rule| rule.selector.start_with?(".") }
      end

      def resolve(tag:, classes:, inline:)
        style = matching_tag_styles(tag)
        @class_rules.each { |rule| style.merge!(rule.style) if classes.include?(rule.selector.delete_prefix(".")) }
        style.merge!(@declarations.parse(inline)).freeze
      end

      private

      def matching_tag_styles(tag)
        @tag_rules.each_with_object({}) { |rule, style| style.merge!(rule.style) if rule.selector == tag }
      end

      def parse(source)
        uncommented = source.gsub(COMMENT_OR_STRING) { |token| token.start_with?("/*") ? " " : token }
        scanner = StringScanner.new(uncommented)
        rules = []
        loop do
          scanner.skip(/\s+/)
          return rules if scanner.eos?

          rules << read_rule(scanner)
        end
      end

      def read_rule(scanner)
        selector = scanner.scan(/(?:[a-z][a-z0-9-]*|\.[a-zA-Z_][a-zA-Z_0-9-]*)\s*\{/)
        raise Error, "Expected a CSS tag or class selector followed by {" unless selector

        body = scanner.scan(/[^{}]*\}/)
        raise Error, "Expected CSS declarations followed by }" unless body

        Rule.new(selector.delete_suffix("{").strip, @declarations.parse(body.delete_suffix("}")))
      end
    end
  end
end
