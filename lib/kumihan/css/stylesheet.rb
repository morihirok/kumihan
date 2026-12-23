# frozen_string_literal: true

require "strscan"
require_relative "declarations"
require_relative "page_rule"
require_relative "root_variables"
require_relative "selector"

module Kumihan
  module Css
    # Resolves matching rules by importance, specificity and source order.
    class Stylesheet
      Rule = Data.define(:selector, :style)
      SCREEN_ONLY = /@media\s+(?:only\s+)?screen(?:\s+and\s+\([^,{};()]+\))*\s*\{/i
      COMMENT_OR_STRING = %r{"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|/\*.*?\*/}m

      attr_reader :page_rule

      def initialize(sources, policy: Policy.new, declarations: Declarations.new(policy:), matched_only: false)
        @pending = {}.compare_by_identity if matched_only
        @declarations = declarations.dup
        @policy = policy
        @variables = RootVariables.new(policy)
        groups = sources.flat_map { |source| parse(source) }
        rules = groups.flat_map { |selectors, body| compile(selectors, body) }
        @rules = rules.sort_by.with_index { |rule, index| [rule.selector.specificity, index] }
      end

      def resolve(element, inline:)
        style = cascade(element, inline)
        style.delete(:line_height) if style[:line_height] == :inherit
        resolve_height(style, element)
        validate_margins(style) unless style[:position] == "fixed" && element.tag == "div"
        style.freeze
      end

      private

      def resolve_height(style, element)
        case style[:height]
        when :full
          @policy.unsupported("Only body supports height: 100%") unless element.tag == "body"
          style.delete(:height)
        when :auto
          style.delete(:height) unless element.tag == "img"
        end
      end

      def cascade(element, inline)
        normal = {}
        important = {}
        @rules.each do |rule|
          next unless rule.selector.match?(element)

          report_once(rule.style)
          normal.merge!(rule.style.normal)
          important.merge!(rule.style.important)
        end
        local = @declarations.layers(inline, variables: @variables)
        normal.merge!(local.normal, important, local.important)
      end

      def report_once(style)
        @pending&.delete(style)&.each { |message| @policy.unsupported(message) }
      end

      def validate_margins(style)
        %i[margin_top margin_bottom].each do |key|
          next unless style[key].is_a?(Numeric) && style[key].negative?

          @policy.unsupported("Negative #{key.to_s.tr("_", "-")} requires a fixed box")
          style.delete(key)
        end
      end

      def parse(source)
        uncommented = source.gsub(COMMENT_OR_STRING) { |token| token.start_with?("/*") ? " " : token }
        scanner = StringScanner.new(uncommented)
        scanner.skip(/\s*@charset\s+"utf-8"\s*;/i)
        rules = []
        loop do
          scanner.skip(/\s+/)
          return rules if scanner.eos?

          next if consume_at_rule?(scanner)

          rules.concat(read_rule(scanner))
        end
      end

      def consume_at_rule?(scanner)
        if scanner.skip(SCREEN_ONLY)
          skip_block(scanner)
        elsif scanner.skip(/@page\s*\{/i)
          start = scanner.pos
          skip_block(scanner)
          register_page(scanner.string.byteslice(start...(scanner.pos - 1)))
        else
          return false
        end
        true
      end

      def register_page(source)
        rule = PageRule.new(source, policy: @policy)
        return @policy.unsupported("Only one @page rule is supported") if @page_rule
        return @policy.unsupported("@page requires four explicit margins") unless rule.explicit_margins?

        @page_rule = rule
      end

      def read_rule(scanner)
        header = scanner.scan(/[^{};]+\{/)
        raise Error, "Expected CSS selectors followed by {" unless header

        body = scanner.scan(/[^{}]*\}/)
        raise Error, "Expected CSS declarations followed by }" unless body

        collect_rule(header.delete_suffix("{").strip, body.delete_suffix("}"))
      end

      def collect_rule(header, body)
        if header.casecmp?("@font-face")
          @declarations.register_font_face(body)
          return []
        end
        return [[parse_selectors(header), body]] unless header == ":root"

        @variables.register(body)
        []
      end

      def compile(selectors, body)
        return [] if selectors.empty?

        style = rule_style(body)
        selectors.map { |selector| Rule.new(selector, style) }
      end

      def rule_style(source)
        return @declarations.layers(source, variables: @variables) unless @pending

        diagnostics = []
        style = @declarations.layers(source, diagnostics:, variables: @variables)
        @pending[style] = diagnostics unless diagnostics.empty?
        style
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
          if source.gsub(/#{Selector::CHILD}(?=\s|>|\z)/, "").include?(":")
            @policy.unsupported("Unsupported CSS pseudo-selector: #{source.strip}")
            next
          end

          Selector.new(source)
        end
      end
    end
  end
end
