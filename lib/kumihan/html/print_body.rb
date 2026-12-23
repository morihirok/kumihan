# frozen_string_literal: true

module Kumihan
  module Html
    # Body margins sit inside the page area, not in the repeating page margin.
    class PrintBody
      def self.fixed_overflow(style)
        keys = %i[position left width top bottom margin_top margin_bottom]
        unless (style.keys - keys).empty? && style.key?(:top) != style.key?(:bottom)
          raise Error, "Expected a fixed box anchored to one vertical edge"
        end

        side = style.key?(:bottom) ? :bottom : :top
        margin = style.fetch(:"margin_#{side}", 0)
        raise Error, "Fixed box requires an absolute margin" unless margin.is_a?(Numeric)

        side == :bottom ? -margin : 0
      end

      def initialize(style, zoom:, standards:)
        @standards = standards
        inset = 8 * Length::UNITS.fetch("px") * zoom
        @margins = Css::Declarations::MARGIN_KEYS.values.to_h { |key| [key, style.fetch(key, inset)] }
        @padding = style.slice(*Css::Declarations::PADDING_KEYS.values)
      end

      def record_first(paragraph, specified)
        return if @first

        @first = paragraph
        @default_top = !specified.key?(:margin_top)
      end

      def wrap(blocks)
        return blocks if blocks.empty?

        children = @padding.fetch(:padding_top, 0).zero? ? collapse(blocks) : blocks
        [Parser::Container.new(children.freeze, @margins.merge(@padding).freeze)]
      end

      private

      # Only collapse through containers without intervening vertical spacing.
      def collapse(blocks)
        first = blocks.first
        if first.equal?(@first)
          first = collapse_paragraph(first)
        elsif first.is_a?(Parser::Container) && first.style.except(:width, :avoid_break).empty?
          first = first.with(children: collapse(first.children).freeze)
        end
        [first, *blocks.drop(1)]
      end

      def collapse_paragraph(paragraph)
        style = paragraph.style
        top = style.fetch(:margin_top, style.fetch(:margin, 0))
        return paragraph unless top.is_a?(Numeric) && @margins[:margin_top].is_a?(Numeric)

        # Quirks mode suppresses the first default margin, not author CSS.
        @margins[:margin_top] = [@margins[:margin_top], top].max if @standards || !@default_top
        paragraph.with(style: style.merge(margin_top: 0))
      end
    end
  end
end
