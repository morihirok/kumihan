# frozen_string_literal: true

module Kumihan
  module Html
    # Move adjoining vertical margins to the outside of each normal-flow box.
    # Sibling flow then takes their maximum during both trial and final layout.
    class MarginCollapse
      def self.normalize(block)
        return block unless block.is_a?(Parser::Container) && !block.children.empty?

        children = block.children.map { |child| normalize(child) }
        new(block.style, children).apply(block)
      end

      def initialize(style, children)
        @style = style.dup
        @children = children
      end

      def apply(block)
        join_empty_blocks if @children.all? { |child| absolute_margins?(child) }
        unless @style[:overflow]
          collapse(:top, 0)
          collapse(:bottom, -1) unless @style[:height]
        end
        @children.clear if @children.one? && spent_gap?(@children.first)
        block.with(style: @style.freeze, children: @children.freeze)
      end

      private

      # An empty block joins the margins on both sides, not two independent gaps.
      def join_empty_blocks
        gap = 0
        @children = @children.filter_map do |child|
          if through?(child)
            gap = [gap, margin(child, :margin_top), margin(child, :margin_bottom)].max
            next
          end
          with_gap(child, :margin_top, gap).tap { gap = 0 }
        end
        finish_gap(gap) if gap.positive?
      end

      def finish_gap(gap)
        if @children.any?
          @children[-1] = with_gap(@children.last, :margin_bottom, gap)
        else
          @children << Parser::Container.new([].freeze, { margin_top: gap }.freeze)
        end
      end

      def with_gap(child, key, gap)
        return child if gap.zero?

        value = margin(child, key)
        return child if value >= gap

        child.with(style: child.style.merge(key => gap).freeze)
      end

      def margin(child, key)
        child.style.fetch(key, child.style.fetch(:margin, 0))
      end

      def spent_gap?(child)
        through?(child) && absolute_margins?(child) &&
          margin(child, :margin_top).zero? && margin(child, :margin_bottom).zero?
      end

      def through?(child)
        return false unless empty_content?(child) && !Parser.empty_box?(child.style)

        !child.style[:page_break_before] && !child.style[:page_break_after]
      end

      def absolute_margins?(child)
        margin(child, :margin_top).is_a?(Numeric) && margin(child, :margin_bottom).is_a?(Numeric)
      end

      def empty_content?(child)
        case child
        when Parser::Container then child.children.empty?
        when Parser::Paragraph then child.tag == "p" && child.text.empty?
        else false
        end
      end

      def collapse(side, index)
        child = @children[index]
        return unless flow_box?(child)
        return if separated?(side, child.style)

        key = :"margin_#{side}"
        adjoining = margins(child, key)
        return unless adjoining.all?(Numeric) && adjoining.last.positive?

        @style[key] = adjoining.max
        @children[index] = child.with(style: child.style.merge(key => 0).freeze)
      end

      def margins(child, key)
        [@style, child.style].map { |style| style.fetch(key, style.fetch(:margin, 0)) }
      end

      def flow_box?(child)
        child.is_a?(Parser::Paragraph) || child.is_a?(Parser::Container)
      end

      def separated?(side, child)
        edge = @style[:"border_#{side}"]
        padding = @style.fetch(:"padding_#{side}", @style.fetch(:padding, 0))
        forced = side == :top ? child[:page_break_before] : child[:page_break_after]
        forced || padding != 0 || (edge ? edge.first : @style.fetch(:border, 0)) != 0
      end
    end
  end
end
