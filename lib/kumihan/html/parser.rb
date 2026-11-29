# frozen_string_literal: true

require "rexml/document"
require_relative "../css/stylesheet"

module Kumihan
  module Html
    # Converts an XML-compatible HTML fragment into report elements.
    class Parser
      PARAGRAPH_TAGS = %w[h1 h2 p].freeze
      STYLE_ATTRIBUTES = %w[style class].freeze
      INHERITED_KEYS = %i[size line_height align].freeze
      CELL_STYLE_KEYS = [*INHERITED_KEYS, :width, :background, :padding, :border, :border_color].freeze
      CELL_EDGE_KEYS = Css::Declarations::EDGE_KEYS.values.freeze
      PARAGRAPH_STYLE_KEYS = %i[size line_height align width margin padding border page_break_before
                                page_break_after].freeze
      Paragraph = Data.define(:tag, :text, :style)
      PAGE_BREAK_KEYS = %i[page_break_before page_break_after].freeze
      Table = Data.define(:header, :rows, :column_widths, :style, :repeat_header)
      Cell = Data.define(:text, :width, :align, :font_size, :line_height, :colspan, :background, :padding, :border,
                         :border_color, :edges)

      def parse(source)
        validate_source(source)
        root = REXML::Document.new("<fragment>#{source}</fragment>").root
        blocks = parse_fragment(root)
        raise Error, "HTML input must contain a report block" if blocks.empty?

        blocks
      rescue REXML::ParseException => e
        raise Error, "Invalid HTML fragment: #{e.message.lines.first&.strip}"
      end

      private

      def parse_fragment(root)
        styles, content = children(root).partition { |element| element.name == "style" }
        @stylesheet = Css::Stylesheet.new(styles.map { |element| stylesheet_text(element) })
        content.flat_map { |element| parse_block(element) }
      end

      def stylesheet_text(element)
        tag(element)
        raise Error, "<style> must contain CSS text" unless element.children.all?(REXML::Text)

        element.texts.map(&:value).join
      end

      def resolve_style(element)
        parent = element.parent
        inherited = parent.is_a?(REXML::Element) ? resolve_style(parent).slice(*INHERITED_KEYS) : {}
        own = @stylesheet.resolve(tag: element.name, classes: element.attributes["class"].to_s.split,
                                  inline: element.attributes["style"])
        inherited.merge(own).freeze
      end

      def validate_source(source)
        raise Error, "HTML input must be valid UTF-8" unless source.valid_encoding?
        return unless source.match?(/<!DOCTYPE|<\?|<%/)

        raise Error, "HTML input cannot contain a doctype, processing instruction, or ERB"
      end

      def parse_block(element)
        case tag(element, allowed_attributes: block_attributes(element))
        when "div" then parse_container(element)
        when *PARAGRAPH_TAGS then [parse_paragraph(element)]
        when "table" then [parse_table(element)]
        else raise Error, "Unsupported HTML block <#{element.name}>"
        end
      end

      def parse_container(element)
        validate_style_keys(resolve_style(element), INHERITED_KEYS, "div")
        children(element).flat_map { |child| parse_block(child) }
      end

      def validate_style_keys(style, allowed, label)
        raise Error, "Unsupported CSS properties on #{label}" unless (style.keys - allowed).empty?
      end

      def block_attributes(element)
        (%w[div table] + PARAGRAPH_TAGS).include?(element.name) ? STYLE_ATTRIBUTES : []
      end

      def parse_paragraph(element)
        style = resolve_style(element)
        validate_style_keys(style, PARAGRAPH_STYLE_KEYS, element.name)
        Paragraph.new(element.name, inline_text(element), style)
      end

      def parse_table(element)
        sections = children(element)
        section = sections.shift if sections.first&.name == "thead"
        header = parse_header(section) if section
        repeat_header = !section || resolve_style(section)[:display] != "table-row-group"
        rows = sections.flat_map { |section| parse_body(section) }
        build_table(header, rows, table_style(element), repeat_header:)
      end

      def table_style(element)
        style = resolve_style(element)
        validate_style_keys(style, PAGE_BREAK_KEYS + INHERITED_KEYS, "table")

        style.slice(*PAGE_BREAK_KEYS)
      end

      def build_table(header, rows, style, repeat_header:)
        raise Error, "HTML table requires at least one body row" if rows.empty?

        widths = column_widths([header, *rows].compact)
        Table.new(header, rows, widths, style, repeat_header)
      end

      def column_widths(rows)
        grid = rows.map { |row| row.flat_map { |cell| [cell.width, *Array.new(cell.colspan - 1)] } }
        validate_column_grid(grid)
        grid.transpose.map do |cells|
          widths = cells.compact.uniq
          raise Error, "Conflicting CSS widths in the same table column" if widths.length > 1

          widths.first
        end
      end

      def validate_column_grid(rows)
        count = rows.first.length
        return if count.positive? && rows.all? { |row| row.length == count }

        raise Error, "HTML table rows must cover the same nonzero number of columns"
      end

      def parse_header(section)
        validate_table_container(section, extra_styles: [:display])
        rows = children(section)
        raise Error, "<thead> must contain one row" unless rows.one?

        parse_row(rows.first, "th")
      end

      def parse_body(element)
        return children(element).map { |row| parse_row(row, "td") } if validate_table_container(element) == "tbody"

        [parse_row(element, "td")]
      end

      def parse_row(element, cell_tag)
        raise Error, "Expected <tr> in table" unless validate_table_container(element) == "tr"

        children(element).map { |cell| parse_cell(cell, cell_tag) }
      end

      def validate_table_container(element, extra_styles: [])
        name = tag(element, allowed_attributes: STYLE_ATTRIBUTES)
        validate_style_keys(resolve_style(element), INHERITED_KEYS + extra_styles, name)
        name
      end

      def parse_cell(cell, cell_tag)
        actual_tag = tag(cell, allowed_attributes: [*STYLE_ATTRIBUTES, "colspan"])
        raise Error, "Expected <#{cell_tag}> in table row" unless actual_tag == cell_tag

        style = resolve_style(cell)
        validate_style_keys(style, CELL_STYLE_KEYS + CELL_EDGE_KEYS, "table cell")

        build_cell(cell, style)
      end

      def build_cell(cell, style)
        span = column_span(cell.attributes["colspan"])
        raise Error, "Set CSS width on single-column cells" if span > 1 && style.key?(:width)

        Cell.new(inline_text(cell), *style.values_at(:width, :align, :size, :line_height), span,
                 *style.values_at(:background, :padding, :border, :border_color),
                 style.slice(*CELL_EDGE_KEYS).freeze)
      end

      def column_span(raw)
        return 1 unless raw

        span = raw.to_i if raw.match?(/\A[0-9]{1,4}\z/)
        return span if span&.between?(1, 1000)

        raise Error, "colspan must be an integer from 1 to 1000"
      end

      def inline_text(element)
        element.children.map { |node| inline_node(node) }.join
               .split("\n", -1).map { |line| line.gsub(/[ \t\r\f]+/, " ").strip }.join("\n")
      end

      def inline_node(node)
        case node
        when REXML::Text then node.value.tr("\r\n", " ")
        when REXML::Comment then ""
        else inline_element(node)
        end
      end

      def inline_element(element)
        case tag(element)
        when "span" then element.children.map { |node| inline_node(node) }.join
        when "br" then line_break(element)
        else raise Error, "Unsupported inline element <#{element.name}>"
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
