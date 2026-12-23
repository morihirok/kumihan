# frozen_string_literal: true

module Kumihan
  module Css
    # Document-wide literal tokens only. Scoped variables and recursive expansion
    # need a per-element cascade rather than a stylesheet substitution.
    class RootVariables
      NAME = /--[a-zA-Z0-9_-]+/
      TOKEN = /"[^"]*"|'[^']*'|var\(\s*(#{NAME})\s*(?:,\s*([^()]+))?\)/

      def initialize(policy)
        @policy = policy
        @values = {}
        @important = {}
      end

      def register(body)
        body.split(";").each do |declaration|
          next if declaration.strip.empty?

          name, _, value = declaration.partition(":").map(&:strip)
          target = value.sub!(/\s*!\s*important\z/i, "") ? @important : @values
          raise Error, "Missing value for #{name}" if value.empty?

          next @policy.unsupported("Expected a literal :root custom property: #{name}") unless literal?(name, value)

          target[name] = value
        end
      end

      def resolve(value)
        return value unless value.include?("var(")

        value.gsub(TOKEN) do |token|
          name, fallback = Regexp.last_match.captures
          @important[name] || @values[name] || fallback || token
        end
      end

      private

      def literal?(name, value)
        name.match?(/\A#{NAME}\z/) && !value.include?("var(")
      end
    end
  end
end
