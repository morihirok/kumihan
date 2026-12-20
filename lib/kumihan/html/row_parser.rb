# frozen_string_literal: true

module Kumihan
  module Html
    # Recognizes direct children that need horizontal layout.
    class Parser
      Row = Data.define(:lines, :style)

      private

      def row_content?(element)
        element.elements.any? do |child|
          next mixed_image?(element) if child.name == "img"
          next false unless row_tag?(child)

          style = resolve_style(child)
          style[:display] == "inline-block" || (child.name == "span" && style.key?(:margin_left))
        end
      end

      def mixed_image?(element)
        element.name == "p" && !image_paragraph?(element)
      end

      def row_tag?(child)
        %w[div span].include?(child.name) || PARAGRAPH_TAGS.include?(child.name)
      end

      def parse_rows(element)
        style = @policy.filter(resolve_style(element), PARAGRAPH_STYLE_KEYS, element.name)
        rows = element.children.slice_after { |node| node.is_a?(REXML::Element) && node.name == "br" }
        lines = rows.filter_map { |nodes| parse_row_items(nodes, style) }
        return [] if lines.empty?

        wrap_container([Row.new(lines.freeze, style.slice(:align))], style)
      end

      def parse_row_items(nodes, style)
        inherited = style.slice(*INHERITED_KEYS)
        items = nodes.filter_map { |node| row_item(node, inherited) }
        return if items.empty?

        items.freeze
      end

      def row_item(node, inherited)
        if node.is_a?(REXML::Element)
          return parse_image(node) if node.name == "img"
          return row_paragraph(node) if row_tag?(node)
        end

        parts = [inline_node(node)].flatten
        return if parts == ["\n"]

        text = normalize_parts(parts)
        Paragraph.new("p", text, inherited) unless text.empty?
      end

      def row_paragraph(node)
        tag(node, allowed_attributes: STYLE_ATTRIBUTES)
        style = resolve_style(node)
        style = style.except(:display) if style[:display] == "inline-block"
        style = @policy.filter(style, PARAGRAPH_STYLE_KEYS, node.name)
        Paragraph.new(node.name, inline_text(node), box_style(style))
      end
    end
  end
end
