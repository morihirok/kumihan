# frozen_string_literal: true

module Kumihan
  module Html
    # Recognizes direct children that need horizontal layout.
    class Parser
      Row = Data.define(:lines, :style)

      Pair = Data.define(:left, :right, :style)

      private

      def parse_siblings(content)
        nodes = content.dup
        [].tap do |result|
          until nodes.empty?
            node = nodes.shift
            result.concat(sibling_blocks(node, nodes))
          end
        end
      end

      def sibling_blocks(node, nodes)
        if sibling_columns?(node, nodes.first)
          pair = aligned_pair(node, nodes.shift)
          return [pair.with(style: pair.style.merge(both_floating: true))]
        end
        return parse_block(node) unless nodes.first && right_float?(node) && row_tag?(nodes.first)

        [aligned_pair(nodes.shift, node)]
      end

      def sibling_columns?(left, right)
        return false unless @browser_defaults && [left.name, right&.name] == %w[div div]

        a = @resolver.resolve(left)
        b = @resolver.resolve(right)
        a[:float] == "left" && b[:float] == "right" && a[:width] && b[:width]
      end

      def right_float?(node)
        row_tag?(node) && @resolver.resolve(node)[:float] == "right"
      end

      def aligned_paragraph(element)
        floats = element.elements.to_a("span").select { |node| right_float?(node) }
        return unless floats.one?

        right = floats.first
        nodes = element.children.reject { |node| node.equal?(right) }
        text = normalize_parts(nodes.flat_map { |node| inline_node(node) })
        return if text.empty?

        paragraph_pair(element, right, text)
      end

      def paragraph_pair(element, right, text)
        style = @policy.filter(@resolver.resolve(element), PARAGRAPH_STYLE_KEYS, "p")
        left = Paragraph.new("p", text, style.slice(*INHERITED_KEYS))
        value = row_paragraph(right, @resolver.resolve(right).except(:float))
        wrap_container([Pair.new(left, value, { stacked: false, floating: true })], style)
      end

      def aligned_children(element, style)
        return single_right_row(element.elements[1], style) if single_right?(element)
        return unless pair_candidate?(element)

        first, second = element.elements.to_a
        return left_columns(first, second, style) if adjacent_columns?(first, second)

        anchored_children(first, second, style)
      end

      def single_right?(element)
        @browser_defaults && element.elements.size == 1 && right_float?(element.elements[1]) &&
          element.texts.all? { |text| text.value.strip.empty? }
      end

      def single_right_row(node, style)
        item = aligned_item(node, @resolver.resolve(node).except(:float))
        outer = @policy.filter(style, PARAGRAPH_STYLE_KEYS, "div")
        wrap_container([Row.new([[item]], { align: "right" })], outer)
      end

      def anchored_children(first, second, style)
        left, right = right_float?(first) ? [second, first] : [first, second]
        return unless right_float?(right) || anchored?(style, right)

        style = style.except(:position) if style[:position] == "relative"
        outer = @policy.filter(style, PARAGRAPH_STYLE_KEYS, "div")
        wrap_container([aligned_pair(left, right)], outer)
      end

      def adjacent_columns?(*nodes)
        @browser_defaults && nodes.all? do |node|
          style = @resolver.resolve(node)
          style[:float] == "left" && style[:width]
        end
      end

      def left_columns(first, second, style)
        columns = [first, second].map { |node| aligned_item(node, @resolver.resolve(node).except(:float)) }
        outer = @policy.filter(style, PARAGRAPH_STYLE_KEYS, "div")
        wrap_container([Pair.new(*columns, { adjacent: true })], outer)
      end

      def pair_candidate?(element)
        element.elements.size == 2 && element.texts.all? { |text| text.value.strip.empty? } &&
          element.elements.all? { |child| row_tag?(child) }
      end

      def anchored?(style, node)
        child = @resolver.resolve(node)
        style[:position] == "relative" && child[:position] == "absolute" && child[:right]
      end

      def aligned_pair(left, right)
        left_style = @resolver.resolve(left)
        left_style = left_style.except(:float) if left_style[:float] == "left"
        right_style = @resolver.resolve(right)
        floating = right_float?(right)
        stacked = !floating && stacked_position?(left_style, right_style)
        right_style = floating ? right_style.except(:float) : right_style.except(:position, :right, :top)
        Pair.new(aligned_item(left, left_style), aligned_item(right, right_style), { stacked:, floating: })
      end

      def stacked_position?(left, right)
        return false if right.key?(:top)

        !@browser_defaults || left[:display] != "inline-block"
      end

      def grouped_column?(node, style)
        node.name == "div" && (style[:height] || node.elements.any? { |e| FLOW_BLOCKS.include?(e.name) })
      end

      def aligned_item(node, style)
        return row_paragraph(node, style) unless grouped_column?(node, style)

        tag(node, allowed_attributes: STYLE_ATTRIBUTES)
        style = style.except(:display) if @browser_defaults && style[:display] == "inline-block"
        allowed = @browser_defaults ? PARAGRAPH_STYLE_KEYS + %i[height max_width] : PARAGRAPH_STYLE_KEYS
        style = @policy.filter(style, allowed, "aligned div")
        raise Error, "A grouped side column requires a width" unless @browser_defaults || style[:width]

        children = flow_blocks(node, FLOW_BLOCKS, style.slice(*INHERITED_KEYS))
        Container.new(children, box_style(style.except(*INHERITED_KEYS)))
      end

      def inline_column_row(element, style)
        item = aligned_item(element, style)
        [Row.new([[item].freeze].freeze, @resolver.resolve(element.parent).slice(:align))]
      end

      def row_content?(element)
        element.elements.any? do |child|
          next mixed_image?(element) if child.name == "img"
          next false unless row_tag?(child)

          style = @resolver.resolve(child)
          style[:display] == "inline-block" || (child.name == "span" && ![nil, 0].include?(style[:margin_left]))
        end
      end

      def mixed_image?(element)
        element.name == "p" && !image_paragraph?(element)
      end

      def row_tag?(child)
        %w[div span].include?(child.name) || PARAGRAPH_TAGS.include?(child.name)
      end

      def parse_rows(element)
        style = @policy.filter(@resolver.resolve(element), PARAGRAPH_STYLE_KEYS, element.name)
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
          return row_element(node) if row_tag?(node)
        end

        parts = [inline_node(node)].flatten
        return if parts == ["\n"]

        text = normalize_parts(parts)
        Paragraph.new("p", text, inherited) unless text.empty?
      end

      def row_element(node)
        style = @resolver.resolve(node)
        return aligned_item(node, style) if @browser_defaults && style[:display] == "inline-block"

        row_paragraph(node, style)
      end

      def row_paragraph(node, style = @resolver.resolve(node))
        tag(node, allowed_attributes: STYLE_ATTRIBUTES)
        style = style.except(:display) if style[:display] == "inline-block"
        keys = @browser_defaults ? PARAGRAPH_STYLE_KEYS + [:max_width] : PARAGRAPH_STYLE_KEYS
        style = @policy.filter(style, keys, node.name)
        Paragraph.new(node.name, inline_text(node), box_style(style))
      end
    end
  end
end
