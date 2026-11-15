# frozen_string_literal: true

require "rexml/document"
require_relative "../css/declarations"

module Kumihan
  module Html
    # Converts an XML-compatible HTML fragment into report elements.
    class Parser
      PARAGRAPH_TAGS = %w[h1 h2 p].freeze
      Paragraph = Data.define(:tag, :text, :style)
      Table = Data.define(:header, :rows, :column_widths)
      Cell = Data.define(:text, :width)

      def parse(source)
        validate_source(source)
        root = REXML::Document.new("<fragment>#{source}</fragment>").root
        blocks = children(root).flat_map { |element| parse_block(element) }
        raise Error, "HTML input must contain a report block" if blocks.empty?

        blocks
      rescue REXML::ParseException => e
        raise Error, "Invalid HTML fragment: #{e.message.lines.first&.strip}"
      end

      private

      def validate_source(source)
        raise Error, "HTML input must be valid UTF-8" unless source.valid_encoding?
        return unless source.match?(/<!DOCTYPE|<\?|<%/)

        raise Error, "HTML input cannot contain a doctype, processing instruction, or ERB"
      end

      def parse_block(element)
        case tag(element, allowed_attributes: paragraph_attributes(element))
        when "div" then children(element).flat_map { |child| parse_block(child) }
        when *PARAGRAPH_TAGS then [parse_paragraph(element)]
        when "table" then [parse_table(element)]
        else raise Error, "Unsupported HTML block <#{element.name}>"
        end
      end

      def paragraph_attributes(element)
        PARAGRAPH_TAGS.include?(element.name) ? ["style"] : []
      end

      def parse_paragraph(element)
        style = Css::Declarations.new.parse(element.attributes["style"])
        Paragraph.new(element.name, inline_text(element), style)
      end

      def parse_table(element)
        sections = children(element)
        header = parse_header(sections.shift) if sections.first&.name == "thead"
        rows = sections.flat_map { |section| parse_body(section) }
        build_table(header, rows)
      end

      def build_table(header, rows)
        raise Error, "HTML table requires at least one body row" if rows.empty?

        widths = column_widths([header, *rows].compact)
        Table.new(header&.map(&:text), rows.map { |row| row.map(&:text) }, widths)
      end

      def column_widths(rows)
        count = rows.first.length
        unless count.positive? && rows.all? { |row| row.length == count }
          raise Error, "HTML table rows must have the same nonzero number of cells"
        end

        rows.transpose.map do |cells|
          widths = cells.filter_map(&:width).uniq
          raise Error, "Conflicting CSS widths in the same table column" if widths.length > 1

          widths.first
        end
      end

      def parse_header(section)
        tag(section)
        rows = children(section)
        raise Error, "<thead> must contain one row" unless rows.one?

        parse_row(rows.first, "th")
      end

      def parse_body(element)
        return children(element).map { |row| parse_row(row, "td") } if tag(element) == "tbody"

        [parse_row(element, "td")]
      end

      def parse_row(element, cell_tag)
        raise Error, "Expected <tr> in table" unless tag(element) == "tr"

        children(element).map { |cell| parse_cell(cell, cell_tag) }
      end

      def parse_cell(cell, cell_tag)
        raise Error, "Expected <#{cell_tag}> in table row" unless tag(cell, allowed_attributes: ["style"]) == cell_tag

        style = Css::Declarations.new.parse(cell.attributes["style"], only: ["width"])
        Cell.new(inline_text(cell), style[:width])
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
