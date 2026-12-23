# frozen_string_literal: true

require "rexml/document"
require_relative "row_parser"
require_relative "table_columns"
require_relative "collapsed_borders"
require_relative "print_body"
require_relative "style_resolver"
require_relative "../layout/inline_text"
require_relative "../layout/table_grid"

module Kumihan
  module Html
    # Converts an XML-compatible HTML fragment into report elements.
    class Parser
      PARAGRAPH_TAGS = %w[h1 h2 h3 h4 h5 h6 p address].freeze
      FLOW_BLOCKS = %w[div table ul img hr].concat(PARAGRAPH_TAGS).freeze
      STYLE_ATTRIBUTES = %w[style class id].freeze
      XML_CHARACTER_REFERENCES = %w[&amp; &apos; &gt; &lt; &quot;].freeze
      NAMED_REFERENCES = { "&nbsp;" => 160, "&yen;" => 165, "&euro;" => 8364, "&pound;" => 163,
                           "&cent;" => 162, "&copy;" => 169, "&reg;" => 174 }.freeze
      INLINE_FACES = { "strong" => :bold, "b" => :bold, "em" => :italic, "i" => :italic }.freeze
      LEADING_COMMENTS = /\A(?:\s*<!--(?>.*?-->))+/m
      MARKUP_TOKEN = /<!--.*?-->|<!\[CDATA\[.*?\]\]>|<(?:"[^"]*"|'[^']*'|[^<>"'])*>/m
      INHERITED_KEYS = StyleResolver::INHERITED_KEYS
      CELL_STYLE_KEYS = [*INHERITED_KEYS, :nowrap, :vertical_align, :height, :width, :background, :padding, :border,
                         :border_color, :box_sizing].freeze
      CELL_EDGE_KEYS = Css::Declarations::EDGE_KEYS.values.freeze
      CELL_PADDING_KEYS = Css::Declarations::PADDING_KEYS.values.freeze
      PARAGRAPH_STYLE_KEYS = (INHERITED_KEYS + CELL_EDGE_KEYS + CELL_PADDING_KEYS +
                              Css::Declarations::MARGIN_KEYS.values +
                              %i[width box_sizing background border_color page_break_before page_break_after
                                 avoid_break]).freeze
      Container = Data.define(:children, :style)
      Image = Data.define(:source, :width, :height, :style) do
        def text
          "\uFFFC"
        end
      end
      Paragraph = Data.define(:tag, :text, :style)
      CellFlow = Data.define(:blocks)
      InlineHeight = Data.define(:parent_size, :parent_height, :height)
      InlinePart = Data.define(:text, :group, :face, :scale, :underline, :color) do
        def decorate(outer_face, factor, underlined, ink)
          with(face: face || outer_face, scale: (scale || 1.0) * factor, underline: underline || underlined,
               color: color || ink)
        end
      end
      INLINE_SPACE = /[ \t\r\f]/
      PAGE_BREAK_KEYS = %i[page_break_before page_break_after avoid_break].freeze
      Relative = Css::Declarations::Relative
      Table = Data.define(:headers, :rows, :column_widths, :style, :repeat_header, :span_widths, :footer_count) do
        def header
          headers.first
        end
      end
      Cell = Data.define(:text, :width, :align, :font_size, :line_height, :colspan, :background, :padding, :border,
                         :border_color, :edges, :padding_edges, :valign, :text_style, :height, :rowspan, :box_sizing)

      def self.empty_box?(style)
        keys = CELL_EDGE_KEYS + CELL_PADDING_KEYS + %i[border padding height]
        keys.any? { |key| style[key] && style[key] != 0 }
      end

      attr_reader :page_rule, :fixed_overflow

      def initialize(base_size: 12, zoom: 1, css: nil, html_defaults: :report, **, &)
        raise Error, "Expected :report or :browser HTML defaults" unless %i[report browser].include?(html_defaults)

        @browser_defaults = html_defaults == :browser
        @external_css = css
        @zoom = zoom
        @base_size = base_size
        @policy = Css::Policy.new(**)
        @declarations = Css::Declarations.new(policy: @policy, zoom:, browser: @browser_defaults, &)
      end

      def parse(source)
        source = normalize_source(source)
        blocks = parse_markup(source)
        raise Error, "HTML input must contain a report block" if blocks.empty?

        blocks
      rescue REXML::ParseException => e
        raise Error, "Invalid HTML fragment: #{e.message.lines.first&.strip}"
      rescue EncodingError => e
        raise Error, "Invalid HTML encoding: #{e.message}"
      ensure
        @resolver = @print_body = nil
      end

      private

      def parse_markup(source)
        source = "<html>#{source}</html>" if source.match?(/\A\s*<(?:head|body)(?:\s|>)/)
        if source.match?(/\A\s*<html(?:\s|>)/)
          parse_document(REXML::Document.new(source).root)
        else
          root = @browser_defaults ? "body" : "fragment"
          parse_fragment(REXML::Document.new("<#{root}>#{source}</#{root}>").root)
        end
      end

      def validate_root(root)
        allowed = %w[lang id class]
        allowed << "xmlns" if root.attributes["xmlns"] == "http://www.w3.org/1999/xhtml"
        tag(root, allowed_attributes: allowed)
      end

      def parse_document(root)
        validate_root(root)
        elements = children(root)
        head = elements.shift if elements.first&.name == "head"
        body = elements.first
        raise Error, "Expected html with optional head and one body" unless elements.one? && body.name == "body"

        tag(body, allowed_attributes: STYLE_ATTRIBUTES)
        parse_fragment(body, head_styles(head))
      end

      def head_styles(head)
        return [] unless head

        tag(head)
        children(head).filter_map do |element|
          case element.name
          when "style" then element
          when "meta", "title" then nil
          else raise Error, "Unsupported HTML head element <#{element.name}>"
          end
        end
      end

      def parse_fragment(root, head_styles = [])
        styles, content = children(root).partition { |element| element.name == "style" }
        sources = (head_styles + styles).map { |element| stylesheet_text(element) }
        sources.unshift(external_stylesheet) unless @external_css.nil?
        sheet = Css::Stylesheet.new(sources, policy: @policy, declarations: @declarations,
                                             matched_only: @browser_defaults)
        @page_rule = sheet.page_rule
        @resolver = StyleResolver.new(sheet, base_size: @base_size)
        document_blocks(root, content)
      end

      def document_blocks(root, content)
        @fixed_overflow = 0
        return parse_siblings(content) unless (@page_rule || @browser_defaults) && root.name == "body"

        @print_body = PrintBody.new(@resolver.resolve(root), zoom: @zoom, standards: @standards)
        @print_body.wrap(parse_siblings(content))
      end

      def external_stylesheet
        raise Error, "Expected CSS text" unless @external_css.is_a?(String)

        source = @external_css.encode(Encoding::UTF_8)
        raise Error, "Invalid CSS encoding" unless source.valid_encoding?

        source
      rescue EncodingError
        raise Error, "Invalid CSS encoding"
      end

      def stylesheet_text(element)
        tag(element, allowed_attributes: ["type"])
        type = element.attributes["type"]
        raise Error, "Expected a CSS style element" if type && type.downcase != "text/css"
        raise Error, "<style> must contain CSS text" unless element.children.all?(REXML::Text)

        element.texts.map(&:value).join
      end

      def normalize_source(source)
        raise Error, "HTML input must be a String" unless source.is_a?(String)

        source = source.encode(Encoding::UTF_8)
        raise Error, "HTML input must be valid UTF-8" unless source.valid_encoding?

        source = document_source(source)
        raise Error, "Unsupported doctype, processing instruction, or ERB" if source.match?(/<!DOCTYPE|<\?|<%/i)

        normalize_void_elements(source)
      end

      def document_source(source)
        source = source.sub(LEADING_COMMENTS, "")
        @standards = !source.sub!(/\A\s*<!doctype\s+html\s*>/i, "").nil?
        if @standards
          source.sub!(LEADING_COMMENTS, "")
          raise Error, "Expected a document after doctype" unless source.match?(%r{\A\s*<(?:html|head|body)(?:\s|/?>)}i)
        end
        source
      end

      def normalize_void_elements(source)
        # Scan whole tokens so markup-like text in comments, CDATA, or attributes stays untouched.
        source.gsub(MARKUP_TOKEN) do |token|
          if token.match?(/\A<(?:br|meta|img|hr|col)(?=[\s>])/) && !token.end_with?("/>")
            "#{token.delete_suffix(">")}/>"
          else
            token
          end
        end
      end

      def parse_block(element)
        return [parse_image(element)] if element.name == "img"

        name = tag(element, allowed_attributes: block_attributes(element))
        case name
        when "div" then parse_container(element)
        when "hr" then [horizontal_rule(element)]
        when "ul" then parse_list(element)
        when *PARAGRAPH_TAGS then parse_paragraph_flow(element)
        when "table" then [parse_table(element)].compact
        else raise Error, "Unsupported HTML block <#{element.name}>"
        end
      end

      def horizontal_rule(element)
        raise Error, "Expected an empty hr" unless element.children.empty?

        style = @policy.filter(@resolver.resolve(element), PARAGRAPH_STYLE_KEYS, "hr")
        defaults = { border_top: [Length::UNITS.fetch("px"), "solid", nil], margin_top: 6, margin_bottom: 6 }
        Paragraph.new("hr", "", box_style(defaults.merge(style)))
      end

      def parse_image(element)
        tag(element, allowed_attributes: [*STYLE_ATTRIBUTES, "src", "alt", "width", "height"])
        image_style = resolved_image_style(element)
        source = element.attributes["src"]
        raise Error, "Expected an empty img with src" if source.to_s.empty? || !element.children.empty?

        Image.new(source, image_size(element, "width"), image_size(element, "height"), image_style)
      end

      def resolved_image_style(element)
        style = @resolver.resolve(element)
        keys = [*INHERITED_KEYS, *PAGE_BREAK_KEYS, :max_width, :max_height]
        keys << :display if style[:display] == "block"
        keys << :width if @browser_defaults
        keys << :height if style[:height] == :auto
        @policy.filter(style, keys, "img")
      end

      def image_size(element, key)
        raw = element.attributes[key]
        return unless raw

        value = Float(raw, exception: false)
        raise Error, "Expected positive image #{key} in pixels" unless value&.finite? && value.positive?

        value * 0.75
      end

      def parse_container(element)
        style = @resolver.resolve(element)
        return fixed_box(element, style) if style[:position] == "fixed"
        return inline_column_row(element, style) if @browser_defaults && style[:display] == "inline-block"

        pair = aligned_children(element, style.except(:overflow))
        return pair if pair

        return parse_rows(element) if row_content?(element)

        container_flow(element, style)
      end

      def container_flow(element, style)
        style = style.except(:position, :top, :right) if style[:position] == "relative"
        children = flow_blocks(element, FLOW_BLOCKS, style.slice(*INHERITED_KEYS))
        keys = PARAGRAPH_STYLE_KEYS + [:max_width]
        keys << :overflow if @browser_defaults
        keys << :height if children.empty? && style[:height].is_a?(Numeric)
        wrap_container(children, @policy.filter(style, keys, "div"))
      end

      def fixed_box(element, style)
        raise Error, "Fixed boxes require @page" unless @page_rule
        raise Error, "Only empty fixed boxes are supported" unless element.elements.empty? &&
                                                                   element.texts.all? { |text| text.value.strip.empty? }

        overflow = PrintBody.fixed_overflow(style.except(*INHERITED_KEYS))
        @fixed_overflow = [@fixed_overflow, overflow].max
        []
      end

      def wrap_container(children, style)
        box = style.except(*INHERITED_KEYS)
        return children if box.empty? || (children.empty? && !empty_spacing?(box))

        [Container.new(children.freeze, box_style(box))]
      end

      def empty_spacing?(box)
        return true if Parser.empty_box?(box)

        @browser_defaults && %i[page_break_before page_break_after margin_top margin_bottom].any? do |key|
          box[key] && box[key] != 0
        end
      end

      def parse_paragraph_flow(element)
        return paragraph_blocks(element) unless element.name == "p"
        return parse_rows(element) if row_content?(element)

        return nested_paragraph_flow(element) if element.elements["p"] || element.elements["ul"]

        aligned_paragraph(element) || paragraph_blocks(element)
      end

      def nested_paragraph_flow(element)
        style = @policy.filter(@resolver.resolve(element), PARAGRAPH_STYLE_KEYS, "p")
        flow_blocks(element, %w[p ul], box_style(style))
      end

      def flow_blocks(element, tags, style)
        groups = element.children.chunk { |node| flow_block?(node, tags) ? :_alone : :inline }
        groups.flat_map do |kind, nodes|
          next anonymous_paragraph(nodes, style) if kind == :inline

          first = nodes.first
          first.name == "span" ? [span_paragraph(first)] : parse_block(first)
        end
      end

      def flow_block?(node, tags)
        node.is_a?(REXML::Element) && (tags.include?(node.name) || block_span?(node))
      end

      def block_span?(node)
        @browser_defaults && node.name == "span" && @resolver.resolve(node)[:display] == "block"
      end

      def span_paragraph(node)
        row_paragraph(node, block_span_padding(@resolver.resolve(node).except(:display)))
      end

      def block_span_padding(style)
        height = style[:line_height]
        return style unless style[:padding_bottom] && height.is_a?(Numeric)

        # TextBox already reserves ink below a short final line.
        extra = [style.fetch(:size, @base_size) - height, 0].max
        style.merge(padding_bottom: [style[:padding_bottom] - extra, 0].max)
      end

      def anonymous_paragraph(nodes, style)
        spans = uniform_spans(nodes) if @browser_defaults
        return anonymous_text(nodes, style) unless spans

        prefix = nodes.take_while { |node| !node.equal?(spans.first) }
        rest = unwrap_spans(nodes.drop(prefix.size), spans)
        anonymous_text(prefix, style) + anonymous_text(rest, style.merge(inline_properties(spans.first)))
      end

      def unwrap_spans(nodes, spans)
        nodes.flat_map { |node| spans.include?(node) ? node.children : [node] }
      end

      def anonymous_text(nodes, style)
        text = normalize_parts(nodes.flat_map { |node| inline_node(node) })
        text.empty? ? [] : [Paragraph.new("anonymous", text, style)]
      end

      def uniform_spans(nodes)
        return unless nodes.all? { |node| span_line_node?(node) }

        spans = nodes.grep(REXML::Element).select { |node| node.name == "span" }
        return if spans.empty?

        spans if uniform_span_style?(spans)
      end

      def uniform_span_style?(spans)
        spans.each { |node| tag(node, allowed_attributes: STYLE_ATTRIBUTES) }
        styles = spans.map { |node| inline_properties(node) }.uniq
        styles.one? && !styles.first[:nowrap]
      end

      def span_line_node?(node)
        return node.value.strip.empty? if node.is_a?(REXML::Text)

        node.is_a?(REXML::Element) && %w[span br].include?(node.name)
      end

      def parse_list(element)
        keys = INHERITED_KEYS + %i[margin_top margin_bottom]
        style = @policy.filter(@resolver.resolve(element), keys, "ul")
        items = list_items(element)
        return items unless @browser_defaults

        size = style.fetch(:size, @base_size)
        defaults = { margin_top: size, margin_bottom: size, padding_left: [30 * @zoom, size].max }
        wrap_container(items, defaults.merge(style))
      end

      def list_items(element)
        children(element).map do |item|
          raise Error, "Expected <li> inside <ul>" unless tag(item, allowed_attributes: STYLE_ATTRIBUTES) == "li"

          style = @policy.filter(@resolver.resolve(item), PARAGRAPH_STYLE_KEYS, "li")
          parts = item.children.flat_map { |node| inline_node(node) }
          parts.unshift("\u2022 ") unless @browser_defaults
          Paragraph.new("li", normalize_parts(parts), box_style(style))
        end
      end

      def block_attributes(element)
        if @browser_defaults && element.name == "table"
          return [*STYLE_ATTRIBUTES, "width", "cellpadding", "cellspacing"]
        end
        return [*STYLE_ATTRIBUTES, "width"] if element.name == "table"

        (%w[div ul hr] + PARAGRAPH_TAGS).include?(element.name) ? STYLE_ATTRIBUTES : []
      end

      def paragraph_properties(element)
        style = @resolver.resolve(element)
        style = style.except(:display, :margin_top, :margin_bottom) if inline_heading?(element)
        keys = PARAGRAPH_STYLE_KEYS
        keys += [:display] if inline_column_paragraph?(element, style)
        @policy.filter(style, keys, element.name)
      end

      def inline_column_paragraph?(element, style)
        return false unless @browser_defaults && element.name == "p" && style[:display] == "inline-block"

        parent = @resolver.resolve(element.parent)
        parent[:float] || parent[:display] == "inline-block"
      end

      def paragraph_blocks(element)
        return image_blocks(element) if image_paragraph?(element)

        style = paragraph_properties(element)
        text = element.elements["div"] ? block_text(element) : inline_text(element)
        paragraph = Paragraph.new(element.name, text, box_style(style))
        @print_body&.record_first(paragraph, @resolver.specified(element))
        [paragraph]
      end

      def image_blocks(element)
        style = @policy.filter(@resolver.resolve(element), PARAGRAPH_STYLE_KEYS, element.name)
        wrap_container([parse_image(children(element).first)], style)
      end

      def image_paragraph?(element)
        element.elements.size == 1 && element.elements.first.name == "img" &&
          element.texts.all? { |text| text.value.strip.empty? }
      end

      def box_style(style)
        result = style.dup
        compact_spacing(result, Css::Declarations::PADDING_KEYS.values, :padding)
        compact_spacing(result, Css::Declarations::MARGIN_KEYS.values, :margin)
        compact_border(result)
        result.freeze
      end

      def compact_spacing(style, keys, key)
        values = style.values_at(*keys).uniq
        return unless values.size == 1 && values.first

        keys.each { |side| style.delete(side) }
        style[key] = values.first
      end

      def compact_border(style)
        values = style.values_at(*CELL_EDGE_KEYS).uniq
        return unless values.size == 1 && values.first

        width, pattern, color = values.first
        return unless pattern == "solid"

        CELL_EDGE_KEYS.each { |side| style.delete(side) }
        style[:border] = width
        style[:border_color] ||= color if color
      end

      def extract_header(sections)
        sections.shift if sections.first&.name == "thead"
      end

      def empty_browser_table?(element)
        @browser_defaults && element.elements.empty?
      end

      def parse_table(element)
        sections = table_children(element)
        columns = extract_columns(sections)
        section = extract_header(sections)
        rows, footer, footer_count = table_row_groups(sections)
        headers = section ? parse_header(section) : [implicit_header(rows)].compact
        style = table_style(element, rows)
        return if empty_browser_table?(element)

        body = parse_body_rows(rows, footer)
        build_table(headers, body, style, columns:, footer_count:, repeat_header: repeating?(section))
      end

      def row_breaks(rows)
        styles = rows.map { |row| @resolver.resolve(row) }
        styles.each_cons(2).with_index(1).filter_map do |(before, after), index|
          index if before[:page_break_after] || after[:page_break_before]
        end.freeze
      end

      def repeating?(section)
        !section || @resolver.resolve(section)[:display] != "table-row-group"
      end

      # Flatten only the row list so selectors still see the original ancestors.
      def table_children(element)
        children(element).flat_map do |child|
          next child unless child.name == "div"

          validate_table_container(child)
          rows = children(child)
          if rows.empty? || rows.any? { |row| row.name != "tr" }
            raise Error, "A table row wrapper must contain only <tr> elements"
          end

          rows
        end
      end

      def parse_body_rows(rows, footer)
        raise Error, "HTML table requires at least one body row" if rows.empty?

        (rows + footer).chunk { |row| row.parent.name == "div" ? row.parent.parent : row.parent }
                       .flat_map { |_, group| parse_row_group(group) }
      end

      def parse_row_group(rows)
        rows.each_with_index.map do |row, index|
          cells = parse_row(row)
          raise Error, "Rowspan extends beyond the row group" if cells.any? { |cell| index + cell.rowspan > rows.size }

          cells
        end
      end

      def table_row_groups(sections)
        footers, body = sections.partition { |section| section.name == "tfoot" }
        raise Error, "HTML table accepts only one <tfoot>" if footers.length > 1

        rows = body.flat_map { |group| row_elements(group) }
        footer = footers.flat_map { |group| row_elements(group) }
        [rows, footer, repeating?(footers.first) ? footer.size : 0]
      end

      def table_pixels(table, key)
        raw = table.attributes[key]
        return unless raw

        pixels = Float(raw.strip, exception: false) if raw.strip.match?(/\A\d+\z/)
        raise Error, "Expected non-negative integer #{key}" unless pixels&.finite?

        pixels * Length::UNITS.fetch("px") * @zoom
      end

      def table_presentation(element)
        hints = percentage_width(element)
        table_pixels(element, "cellpadding") if empty_browser_table?(element)
        spacing = table_pixels(element, "cellspacing")
        hints[:border_spacing] = [spacing, spacing].freeze if spacing
        hints
      end

      def table_style(element, rows)
        style = @resolver.resolve(element, presentation: table_presentation(element))
        style = style.except(:vertical_align) if @browser_defaults
        allowed = [*PAGE_BREAK_KEYS, *INHERITED_KEYS, :width, :table_layout, :border_collapse, :border_spacing,
                   :margin_top, :margin_bottom]
        allowed.push(:padding_top, :padding_bottom) if @browser_defaults
        allowed.concat(CELL_EDGE_KEYS, [:border_radius]) if style[:border_collapse] == "collapse"
        @policy.filter(style, allowed, "table").except(*INHERITED_KEYS).merge(row_breaks: row_breaks(rows))
      end

      def build_table(headers, rows, style, columns:, **pagination)
        cells, style = table_boxes(headers + rows, style)
        widths, spans = column_widths(cells, columns, style)
        box = style.slice(:width, :row_breaks, :table_layout, :margin_top, :margin_bottom, :border_spacing,
                          :padding_top, :padding_bottom, *PAGE_BREAK_KEYS)
        box = box.except(:padding_top, :padding_bottom) if style[:border_collapse] == "collapse"
        header_rows = cells.shift(headers.length)
        Table.new(header_rows, cells, widths, box, pagination.fetch(:repeat_header), spans,
                  pagination.fetch(:footer_count))
      end

      def table_boxes(rows, style)
        if style[:border_collapse] == "collapse"
          rows = CollapsedBorders.new(style, @zoom).resolve(rows)
          style = style.except(:border_spacing)
        elsif separate_table?(style)
          style = { border_spacing: [1.5 * @zoom] * 2 }.merge(style)
        end
        [size_cells(rows, style), style]
      end

      def separate_table?(style)
        @browser_defaults || style[:border_collapse] == "separate" || style.key?(:border_spacing)
      end

      def parse_header(section)
        validate_table_container(section, extra_styles: [:display])
        rows = table_children(section)
        raise Error, "<thead> must contain at least one row" if rows.empty?

        parse_row_group(rows)
      end

      def implicit_header(rows)
        return unless rows.first&.name == "tr"

        cells = children(rows.first)
        return if cells.empty? || cells.any? { |cell| cell.name != "th" }

        parse_row_group([rows.shift]).first
      end

      def row_elements(element)
        return [element] unless %w[tbody tfoot].include?(element.name)

        extra = @resolver.resolve(element)[:display] == "table-row-group" ? [:display] : []
        validate_table_container(element, extra_styles: extra)
        table_children(element)
      end

      def parse_row(element)
        # The paginator already keeps every row intact when it fits on a fresh page.
        name = validate_table_container(element, extra_styles: CELL_EDGE_KEYS + PAGE_BREAK_KEYS + [:background])
        raise Error, "Expected <tr> in table" unless name == "tr"

        children(element).map { |cell| parse_cell(cell) }
      end

      def validate_table_container(element, extra_styles: [])
        attributes = element.name == "tr" ? [*STYLE_ATTRIBUTES, "valign"] : STYLE_ATTRIBUTES
        name = tag(element, allowed_attributes: attributes)
        vertical_alignment(element) if name == "tr"

        @policy.filter(@resolver.resolve(element), INHERITED_KEYS + extra_styles, name)
        name
      end

      def vertical_alignment(element)
        value = element.attributes["valign"]&.downcase
        return value if !value || %w[top middle bottom].include?(value)

        raise Error, "Expected valign top, middle or bottom"
      end

      def parse_cell(cell)
        actual_tag = tag(cell,
                         allowed_attributes: [*STYLE_ATTRIBUTES, "align", "valign", "colspan", "rowspan", "width"])
        raise Error, "Expected <td> or <th> in table row" unless %w[td th].include?(actual_tag)

        style = resolved_cell_style(cell)
        style = style.merge(box_sizing: :attribute) if cell.attributes["width"] && !style[:box_sizing]
        wrapper = single_cell_span(cell)
        style = span_cell_style(wrapper, style) if wrapper
        build_cell(cell, style, wrapper || cell)
      end

      def single_cell_span(cell)
        return unless @browser_defaults && cell.elements.size == 1 && cell.elements[1].name == "span"
        return unless cell.texts.all? { |text| text.value.strip.empty? }

        cell.elements[1]
      end

      def span_cell_style(span, box)
        tag(span, allowed_attributes: STYLE_ATTRIBUTES)
        style = @resolver.resolve(span)
        properties = cell_span_properties(style)
        properties = block_span_padding(properties) if style[:display] == "block"
        result = box.merge(properties, span_padding(properties, box))
        return result if style[:display] == "block"

        result[:inline_end] = properties[:padding_right] if properties[:padding_right]
        inline_height(box, result)
      end

      def cell_span_properties(style)
        style = style.except(:display) if %w[inline block].include?(style[:display])
        keys = INHERITED_KEYS + CELL_PADDING_KEYS + [:nowrap]
        @policy.filter(style, keys, "span")
      end

      def inline_height(parent, child)
        return child unless parent[:line_height] && child[:line_height]

        size = parent.fetch(:size, @base_size)
        height = InlineHeight.new(size, parent[:line_height], child[:line_height])
        child.merge(line_height: height)
      end

      def span_padding(properties, box)
        padding = box.fetch(:padding, Length::UNITS.fetch("px") * @zoom)
        properties.slice(*CELL_PADDING_KEYS).to_h { |key, value| [key, box.fetch(key, padding) + value] }
      end

      def cell_presentation(cell)
        hints = cell_alignment(cell).merge(percentage_width(cell))
        return hints unless @browser_defaults

        table = cell.parent
        table = table.parent until table.name == "table"
        padding = table_pixels(table, "cellpadding")
        CELL_PADDING_KEYS.each { |key| hints[key] = padding } if padding
        hints
      end

      def resolved_cell_style(cell)
        style = @resolver.resolve(cell, presentation: cell_presentation(cell))
        # A definite maximum does not cap a cell's percentage contribution.
        style = style.except(:max_width) if percentage_cell?(style)
        style = @policy.filter(style, CELL_STYLE_KEYS + CELL_EDGE_KEYS + CELL_PADDING_KEYS, "table cell")

        row_style = @resolver.resolve(cell.parent).slice(*CELL_EDGE_KEYS, :background)
        box = box_style(row_style.merge(style))
        @browser_defaults ? cell_heading_style(cell, box) : box
      end

      def percentage_cell?(style)
        @browser_defaults && style[:width].is_a?(Relative) &&
          (style[:max_width].is_a?(Numeric) || style[:max_width].is_a?(Css::Declarations::ViewportWidth))
      end

      def cell_heading_style(cell, box)
        return box unless cell.elements.size == 1 && cell.texts.all? { |text| text.value.strip.empty? }

        heading = cell.elements[1]
        return box unless Css::Defaults::HEADING_SIZES.key?(heading.name) && text_block?(heading)

        style = @resolver.resolve(heading, presentation: box.slice(:align))
        merge_heading(box, style)
      end

      def merge_heading(box, style)
        padding = box.fetch(:padding, Length::UNITS.fetch("px") * @zoom)
        box.merge(style.slice(*INHERITED_KEYS),
                  padding_top: box.fetch(:padding_top, padding) + style.fetch(:margin_top),
                  padding_bottom: box.fetch(:padding_bottom, padding) + style.fetch(:margin_bottom))
      end

      def cell_alignment(cell)
        raw = cell.attributes["align"]
        return {} unless raw

        align = raw.downcase
        raise Error, "Cell align must be left, center, or right" unless %w[left center right].include?(align)

        { align: }
      end

      def percentage_width(element)
        raw = element.attributes["width"]
        return {} unless raw

        percent = Float(raw.delete_suffix("%"), exception: false) if raw.match?(/\A\d+(?:\.\d+)?%\z/)
        unless percent&.finite? && percent.positive? && percent <= 100
          raise Error, "HTML width attribute must be a percentage greater than 0% and at most 100%"
        end

        { width: Relative.new(percent / 100.0) }
      end

      def cell_content(cell, style)
        table = cell.elements["table"]
        return cell_text(cell, style) unless table

        raise Error, "A nested table must be the only cell content" unless children(cell).one?
        raise Error, "Only one level of nested tables is supported" if table.elements[".//table"]

        tag(table, allowed_attributes: block_attributes(table))
        parse_table(table) || ""
      end

      def cell_text(cell, style)
        return span_flow(cell, style) if style[:line_height].is_a?(InlineHeight) && cell.elements["div"]

        chunks = block_chunks(cell, nowrap: style[:nowrap])
        return join_block_parts(chunks.map(&:last)) unless mixed_heading?(chunks)

        heading_flow(chunks, style)
      end

      def heading_flow(chunks, style)
        blocks = chunks.map do |node, text|
          properties = block_heading?(node) ? @resolver.resolve(node) : style
          Paragraph.new("cell", text, properties)
        end
        CellFlow.new(blocks.freeze)
      end

      def span_flow(cell, style)
        groups = cell.children.chunk_while { |a, b| !text_block?(a) && !text_block?(b) }
        blocks = groups.filter_map { |nodes| span_block(nodes, style) }
        blocks.empty? ? "" : CellFlow.new(blocks.freeze)
      end

      def span_block(nodes, style)
        spans = uniform_spans(nodes)
        properties = spans ? nested_span_style(style, spans.first) : style
        text = block_chunk_text(spans ? unwrap_spans(nodes, spans) : nodes, style[:nowrap])
        Paragraph.new("cell", text, properties) unless text.empty?
      end

      def nested_span_style(style, span)
        height = style.fetch(:line_height)
        parent = { size: height.parent_size, line_height: height.parent_height }
        inline_height(parent, style.merge(inline_properties(span)))
      end

      def mixed_heading?(chunks)
        @browser_defaults && chunks.size > 1 && chunks.any? { |node, _| block_heading?(node) }
      end

      def block_heading?(node)
        text_block?(node) && Css::Defaults::HEADING_SIZES.key?(node.name)
      end

      def build_cell(cell, style, content)
        span = span_length(cell, "colspan")

        Cell.new(cell_content(content, style), *style.values_at(:width, :align, :size, :line_height), span,
                 *style.values_at(:background, :padding, :border, :border_color),
                 style.slice(*CELL_EDGE_KEYS).freeze, style.slice(*CELL_PADDING_KEYS).freeze,
                 cell_valign(cell, style),
                 style.slice(:color, :bold, :letter_spacing, :word_break, :overflow_wrap, :inline_end).freeze,
                 style[:height],
                 span_length(cell, "rowspan"), style[:box_sizing])
      end

      def cell_valign(cell, style)
        return style[:vertical_align] if style[:vertical_align]

        vertical_alignment(cell) || vertical_alignment(cell.parent) || (@browser_defaults ? "middle" : "top")
      end

      def span_length(cell, name)
        raw = cell.attributes[name]
        return 1 unless raw

        span = raw.to_i if raw.match?(/\A[0-9]{1,4}\z/)
        return span if span&.between?(1, 1000)

        raise Error, "#{name} must be an integer from 1 to 1000"
      end

      def inline_text(element, nowrap: false)
        face = :italic if element.name == "address"
        inline_content(element.children, nowrap, face:)
      end

      def inline_content(nodes, nowrap, face: nil)
        parts = nodes.flat_map { |node| inline_node(node) }
        parts = decorate_parts(parts, face, 1) if face
        return normalize_parts(parts) unless nowrap

        runs = parts.chunk { |part| part.is_a?(Image) }
        normalize_parts(runs.flat_map { |images, run| images ? run : unbreakable_parts(run) })
      end

      def block_text(element, nowrap: false)
        join_block_parts(block_chunks(element, nowrap:).map(&:last))
      end

      def block_chunks(element, nowrap: false)
        chunks = element.children.chunk_while { |left, right| !text_block?(left) && !text_block?(right) }
        chunks.filter_map do |nodes|
          text = block_chunk_text(nodes, nowrap)
          [nodes.first, text] unless text.empty?
        end
      end

      def text_block?(node)
        return false unless node.is_a?(REXML::Element)
        return false if inline_heading?(node)
        return @resolver.resolve(node)[:display] != "inline" if node.name == "div"

        PARAGRAPH_TAGS.include?(node.name)
      end

      def block_chunk_text(nodes, nowrap)
        heading = nodes.first
        return inline_content(nodes, nowrap) unless text_block?(heading)

        tag(heading, allowed_attributes: @browser_defaults ? STYLE_ATTRIBUTES : ["class"])
        return block_text(heading, nowrap:) if heading.name == "p" && heading.elements["p"]

        inline_text(heading, nowrap:)
      end

      def inline_lines(part)
        return part.lines unless part.is_a?(String)

        part.split("\n", -1).map { |line| line.chars.freeze }
      end

      def join_block_parts(parts)
        return parts.join("\n") if parts.all?(String)

        Layout::InlineText.new(parts.flat_map { |part| inline_lines(part) }.freeze)
      end

      def normalize_parts(parts)
        return normalize_lines(parts.join) if parts.all?(String)

        tokens = parts.flat_map { |part| inline_tokens(part) }
        Layout::InlineText.new(normalized_token_lines(tokens).freeze)
      end

      def normalized_token_lines(tokens)
        lines = tokens.slice_after { |char, _group| char == "\n" }.map do |line|
          line.pop if line.last.first == "\n"
          normalize_inline_line(line)
        end
        lines.pop if lines.last&.empty? && tokens.last.first != "\n"
        lines
      end

      def inline_tokens(part)
        return [[part.text, part, nil, nil]] if part.is_a?(Image)
        return part.chars.map { |char| [char, nil, nil, nil] } if part.is_a?(String)

        part.text.chars.map { |char| [char, part.group, part.face, part.scale, part.underline, part.color] }
      end

      def normalize_inline_line(tokens)
        trimmed = collapse_inline_spaces(tokens).drop_while { |char, _| char == " " }
        trimmed.pop if trimmed.last&.first == " "
        inline_units(trimmed)
      end

      def inline_units(tokens)
        runs = tokens.chunk_while { |left, right| left[1]&.equal?(right[1]) }
        runs.map { |run| inline_unit(run) }.freeze
      end

      def inline_unit(tokens)
        return tokens.first[1] if tokens.first[1].is_a?(Image)
        return tokens.map(&:first).join.freeze unless styled_tokens?(tokens)

        styled_unit(tokens)
      end

      def styled_unit(tokens)
        spans = tokens.chunk { |token| inline_style(token) }.map do |style, run|
          Layout::InlineSpan.new(run.map(&:first).join.freeze, *style)
        end
        Layout::InlineUnit.new(spans.freeze)
      end

      def styled_tokens?(tokens)
        tokens.any? { |_, _, face, scale| face || scale }
      end

      def inline_style(token)
        [token[2] || :regular, token[3] || 1.0, token[4] || false, token[5]]
      end

      def collapse_inline_spaces(tokens)
        runs = tokens.chunk_while { |left, right| INLINE_SPACE.match?(left.first) && INLINE_SPACE.match?(right.first) }
        runs.map do |run|
          char, *properties = run.first
          [INLINE_SPACE.match?(char) ? " " : char, *properties]
        end
      end

      def normalize_lines(text)
        normalized = text.split("\n", -1).map { |line| line.gsub(/[ \t\r\f]+/, " ").strip }.join("\n")
        # A single explicit blank line cannot be represented by an empty string.
        return Layout::InlineText.new([[].freeze].freeze) if normalized == "\n"

        normalized.delete_suffix("\n")
      end

      def inline_node(node)
        case node
        when REXML::Text then transformed_text(node)
        when REXML::Comment then ""
        else inline_child(node)
        end
      end

      def inline_child(node)
        return parse_image(node) if node.name == "img" && %w[td th].include?(node.parent.name)

        inline_element(node)
      end

      def transformed_text(node)
        text = decoded_text(node).tr("\r\n", " ")
        case @resolver.resolve(node.parent)[:text_transform]
        when "uppercase" then text.upcase
        when "lowercase" then text.downcase
        else text
        end
      end

      def decoded_text(node)
        return node.value if node.is_a?(REXML::CData)

        # Work on escaped text so &amp;nbsp; is decoded only once.
        source = node.to_s.gsub(REXML::Text::REFERENCE) { |reference| xml_character_reference(reference) }
        REXML::Text.unnormalize(source)
      end

      def xml_character_reference(reference)
        return "&##{NAMED_REFERENCES.fetch(reference)};" if NAMED_REFERENCES.key?(reference)
        return reference if reference.start_with?("&#") || XML_CHARACTER_REFERENCES.include?(reference)

        raise Error, "Unsupported HTML character reference #{reference}"
      end

      def inline_heading?(element)
        @browser_defaults && Css::Defaults::HEADING_SIZES.key?(element.name) &&
          %w[inline inline-block].include?(@resolver.resolve(element)[:display])
      end

      def inline_element(element)
        return styled_inline(element) if inline_heading?(element)
        return styled_inline(element) if element.name == "div" && @resolver.resolve(element)[:display] == "inline"

        case element.name
        when "span", "label", "small", "u", *INLINE_FACES.keys then styled_inline(element)
        when "a" then link_text(element)
        when "br"
          tag(element)
          line_break(element)
        else raise Error, "Unsupported inline element <#{element.name}>"
        end
      end

      def link_text(element)
        tag(element, allowed_attributes: [*STYLE_ATTRIBUTES, "href", "title", "target", "rel"])
        parts = element.children.flat_map { |node| inline_node(node) }
        unless @browser_defaults
          @declarations.parse(element.attributes["style"], context: "a")
          return parts
        end

        browser_link(element, parts)
      end

      def browser_link(element, parts)
        style = @policy.filter(@resolver.specified(element), %i[color text_decoration], "a")
        linked = !element.attributes["href"].nil?
        ink = style.key?(:color) ? @resolver.resolve(element)[:color] : ([0, 0, 238.fdiv(255)] if linked)
        underline = style.fetch(:text_decoration, linked ? "underline" : "none") == "underline"
        decorate_parts(parts, nil, 1, underline:, color: ink)
      end

      def styled_inline(element)
        tag(element, allowed_attributes: STYLE_ATTRIBUTES)
        style = inline_properties(element)
        parent_size = @resolver.resolve(element.parent).fetch(:size, @base_size)
        scale = style.fetch(:size, parent_size).fdiv(parent_size)
        face = inline_face(element, style)
        parts = element.children.flat_map { |node| inline_node(node) }
        parts = decorate_parts(parts, face, scale, underline: element.name == "u")
        style[:nowrap] ? unbreakable_parts(parts) : parts
      end

      def inline_face(element, style)
        inline_heading?(element) && style[:bold] ? :bold : INLINE_FACES[element.name]
      end

      def inline_properties(element)
        style = @resolver.resolve(element)
        return style if inline_heading?(element)

        style = style.except(:display) if style[:display] == "inline"
        return @policy.filter(style, INHERITED_KEYS + [:nowrap], element.name) if %w[span div].include?(element.name)

        @policy.filter(@resolver.specified(element), %i[size text_transform], element.name)
        style.slice(:size)
      end

      def decorate_parts(parts, face, scale, underline: false, color: nil)
        return parts unless face || scale != 1 || underline || color

        parts.map do |part|
          part = InlinePart.new(part, nil, nil, nil, false, nil) if part.is_a?(String)
          part.decorate(face, scale, underline, color)
        end
      end

      def unbreakable_parts(parts)
        group = Object.new
        parts.map do |part|
          part.is_a?(String) ? InlinePart.new(part, group, nil, nil, false, nil) : part.with(group:)
        end
      end

      def line_break(element)
        raise Error, "<br /> must be empty" unless element.children.empty?

        "\n"
      end

      def children(element)
        if element.texts.any? { |text| !text.value.strip.empty? }
          raise Error, "Expected child elements inside <#{element.name}>"
        end

        element.elements.to_a
      end

      def tag(element, allowed_attributes: [])
        attributes = element.attributes.to_a.map(&:expanded_name)
        unless element.prefix.empty? && (attributes - allowed_attributes).empty?
          raise Error, "Unsupported HTML attributes or namespace on <#{element.expanded_name}>"
        end

        element.name
      end
    end
  end
end
