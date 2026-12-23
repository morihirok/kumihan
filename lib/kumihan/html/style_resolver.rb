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
        @positions = {}.compare_by_identity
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
        resolve_color(element, style)
        size = style[:size]
        style[:size] = size.points(inherited.fetch(:size, @base_size)) if size.is_a?(Css::Declarations::Relative)
        resolve_edges(style, style.fetch(:size, @base_size))
        Css::Defaults.apply_margins(element.name, style, @base_size)
        style.freeze
      end

      def resolve_color(element, style)
        color = style[:color]
        return unless color.is_a?(Css::Declarations::Translucent)

        background = style[:background]
        parent = element.parent
        while !background && selector(parent)
          background = resolve(parent)[:background]
          parent = parent.parent
        end
        style[:color] = color.over(background || [1, 1, 1])
      end

      def resolve_spacing(style, size)
        height = style[:line_height]
        style.delete(:line_height) if height == :normal
        style[:line_height] = height.factor * size if height.is_a?(Css::Declarations::PercentageHeight)
        [*Css::Declarations::PADDING_KEYS.values, :letter_spacing].each do |key|
          value = style[key]
          style[key] = value.points(size) if value.is_a?(Css::Declarations::Relative)
        end
      end

      def resolve_edges(style, size)
        resolve_spacing(style, size)
        Css::Declarations::EDGE_KEYS.each_value do |key|
          edge = style[key]
          next unless edge && edge.first.is_a?(Css::Declarations::Relative)

          style[key] = [Css::Declarations.snap_border(edge.first.points(size)), *edge.drop(1)].freeze
        end
      end

      def selector(element)
        return unless element.is_a?(REXML::Element) && !element.is_a?(REXML::Document) && element.name != "fragment"

        @selectors[element] ||= build_selector(element)
      end

      def sibling_position(element)
        unless @positions.key?(element)
          siblings = element.parent.elements.to_a
          siblings.each_with_index { |child, i| @positions[child] = [i + 1, i + 1 == siblings.size] }
        end
        @positions.fetch(element)
      end

      def build_selector(element)
        Css::Selector::Element.new(
          element.name, element.attributes["id"], element.attributes["class"].to_s.split, selector(element.parent),
          *sibling_position(element)
        )
      end
    end
  end
end
