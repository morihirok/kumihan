# frozen_string_literal: true

require_relative "../layout/table_layout"

module Kumihan
  module Html
    # Resolve column declarations before filling gaps from cell widths.
    class Parser
      ContentWidth = Data.define(:length, :extra, :implicit)

      private

      def size_cells(rows, style)
        padding = style.key?(:border_spacing) ? Length::UNITS.fetch("px") : Layout::TableLayout::PADDING
        padding *= @zoom
        rows.map { |row| row.map { |cell| size_cell(cell, padding, style.key?(:width)) } }
      end

      def size_cell(cell, padding, sized)
        return cell unless cell.box_sizing || (sized && cell.width)

        insets = Layout::TableLayout.insets(cell, padding: cell.padding || padding)
        apply_box_sizing(cell, insets)
      end

      def apply_box_sizing(cell, insets)
        sizing = cell.box_sizing
        if cell.width && [nil, "content-box"].include?(sizing)
          content_width_cell(cell, insets)
        elsif sizing == "border-box" && cell.height
          cell.with(height: [cell.height - insets[:top] - insets[:bottom], 0].max)
        else
          cell
        end
      end

      def content_width_cell(cell, insets)
        width = ContentWidth.new(cell.width, insets[:left] + insets[:right], cell.box_sizing.nil?)
        cell.with(width:)
      end

      def extract_columns(sections)
        sections.shift(sections.take_while { |node| %w[col colgroup].include?(node.name) }.size)
      end

      def column_widths(rows, columns, style)
        message = "HTML table rows must cover the same nonzero number of columns"
        grid = Layout::TableGrid.new(rows, error_message: message)
        declared = []
        columns.each { |node| append_columns(declared, node, grid.column_count) }
        source = style[:table_layout] == "fixed" ? grid.rows.take(1) : grid.rows
        collect_widths(source, declared, grid.column_count)
      end

      def collect_widths(source, declared, count)
        slots = source.flatten(1).select { |slot| slot.cell.width }
        singles, spans = slots.partition { |slot| slot.span == 1 }
        [merge_widths(singles, declared, count), spans]
      end

      def merge_widths(source, declared, count)
        widths = Array.new(count)
        source.each do |slot|
          record_width(widths, slot.column, slot.cell.width) unless declared[slot.column]
        end
        widths.each_index.map { |index| declared[index] || widths[index] }
      end

      def append_columns(widths, node, limit, fallback = nil)
        width = declared_width(node) || fallback
        nested = children(node)
        if nested.empty?
          append_span(widths, node, limit, width)
        else
          validate_group(node, nested)
          nested.each { |child| append_columns(widths, child, limit, width) }
        end
      end

      def declared_width(node)
        tag(node, allowed_attributes: [*STYLE_ATTRIBUTES, "span", "width"])
        style = @resolver.resolve(node, presentation: percentage_width(node))
        @policy.filter(style, INHERITED_KEYS + [:width], node.name)[:width]
      end

      def append_span(widths, node, limit, width)
        span = span_length(node, "span")
        raise Error, "Too many declared table columns" if widths.size + span > limit

        widths.concat(Array.new(span, width))
      end

      def validate_group(node, nested)
        return if node.name == "colgroup" && !node.attributes["span"] && nested.all? { |child| child.name == "col" }

        raise Error, "Only a colgroup without span may contain col elements"
      end

      def record_width(widths, column, width)
        raise Error, "Conflicting CSS widths in the same table column" if widths[column] && !widths[column].eql?(width)

        widths[column] = width
      end
    end
  end
end
