# frozen_string_literal: true

module Kumihan
  module Css
    # A selector is a sequence of compound selectors joined by whitespace or >.
    class Selector
      Element = Data.define(:tag, :id, :classes, :parent, :first_child)
      Compound = Data.define(:tag, :ids, :classes, :first_child) do
        def matches?(element)
          return false if first_child && !element.first_child

          (!tag || tag == element.tag) && ids.all? { |id| id == element.id } && (classes - element.classes).empty?
        end
      end
      IDENTIFIER = /[a-zA-Z_-][a-zA-Z0-9_-]*/
      COMPOUND = /\A(?:#{IDENTIFIER}|\*)?(?:[.#]#{IDENTIFIER})*\z/

      attr_reader :specificity

      def initialize(source)
        parts = source.strip.split(/(\s*>\s*|\s+)/, -1)
        raise Error, "Empty CSS selector" if parts.empty?

        @steps = parts.each_slice(2).map { |part, separator| [compound(part), separator&.include?(">")] }
        @specificity = specificity_of(@steps.map(&:first))
      end

      def match?(element)
        return false unless @steps.last.first.matches?(element)
        return true if @steps.one?

        # Keep all viable ancestors: the nearest match may fail an earlier child constraint.
        candidates = [element]
        (@steps.size - 2).downto(0) do |index|
          part, direct = @steps[index]
          candidates = parents(candidates, direct).select { |parent| part.matches?(parent) }
          return false if candidates.empty?
        end
        true
      end

      private

      def specificity_of(compounds)
        ids = compounds.sum { |part| part.ids.size }
        classes = compounds.sum { |part| part.classes.size } + compounds.count(&:first_child)
        [ids, classes, compounds.count(&:tag)].freeze
      end

      def compound(part)
        first_child = part.end_with?(":first-child")
        part = part.delete_suffix(":first-child")
        raise Error, "Invalid or unsupported CSS selector: #{part}" unless valid_part?(part, first_child)

        tag = part[/\A#{IDENTIFIER}/]&.downcase
        Compound.new(tag, part.scan(/#(#{IDENTIFIER})/).flatten, part.scan(/\.(#{IDENTIFIER})/).flatten, first_child)
      end

      def valid_part?(part, first_child)
        (first_child || !part.empty?) && COMPOUND.match?(part)
      end

      def parents(candidates, direct)
        return candidates.filter_map(&:parent) if direct

        ancestors = []
        parent = candidates.first.parent
        while parent
          ancestors << parent
          parent = parent.parent
        end
        ancestors
      end
    end
  end
end
