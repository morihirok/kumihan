# frozen_string_literal: true

require "rexml/document"
require_relative "../css/defaults"
require_relative "../css/stylesheet"

module Kumihan
  module Html
    # Resolves styles for one document. Only the ordinary inherited style is
    # reusable: presentation attributes belong to a particular rendering context.
    class StyleResolver
      INHERITED_KEYS = %i[size line_height align color bold letter_spacing word_break overflow_wrap
                          text_transform].freeze
      EMPTY = {}.freeze

      def initialize(stylesheet, base_size:)
        @stylesheet = stylesheet
        @base_size = base_size
        @selectors = {}.compare_by_identity
        @specified = {}.compare_by_identity
        @computed = {}.compare_by_identity
      end

      def resolve(element, presentation: EMPTY)
        return @computed[element] if presentation.empty? && @computed.key?(element)
        return EMPTY unless selector(element)

        inherited = resolve(element.parent).slice(*INHERITED_KEYS)
        style = compute(element, inherited, presentation)
        @computed[element] = style if presentation.empty?
        style
      end

      def specified(element)
        @specified[element] ||= @stylesheet.resolve(selector(element), inline: element.attributes["style"])
      end

      private

      def compute(element, inherited, presentation)
        defaults = Css::Defaults.for(element.name, inherited, @base_size)
        style = inherited.merge(defaults, presentation, specified(element))
        size = style[:size]
        style[:size] = size.points(inherited.fetch(:size, @base_size)) if size.is_a?(Css::Declarations::Relative)
        Css::Defaults.apply_margins(element.name, style, @base_size)
        style.freeze
      end

      def selector(element)
        return unless element.is_a?(REXML::Element) && !element.is_a?(REXML::Document) && element.name != "fragment"

        @selectors[element] ||= Css::Selector::Element.new(
          element.name, element.attributes["id"], element.attributes["class"].to_s.split, selector(element.parent)
        )
      end
    end
  end
end
