# frozen_string_literal: true

module Kumihan
  module Html
    # Split interior strokes between neighboring cells so layout and painting
    # use the same shared width. Keep perimeter strokes inside the table.
    class CollapsedBorders
      SIDES = %i[border_top border_right border_bottom border_left].freeze

      def initialize(style, zoom)
        @padding = Length::UNITS.fetch("px") * zoom
        @style = style
      end

      Segment = Data.define(:start, :finish, :edges, :side) do
        def stroke
          edges.fetch(side)
        end
      end

      def resolve(rows)
        edges = resolve_edges(rows)
        rows.zip(edges).map { |row, sides| apply(row, sides) }
      end

      private

      def resolve_edges(rows)
        lines = Hash.new { |hash, key| hash[key] = [] }
        grid = Layout::TableGrid.new(rows)
        edges = grid.rows.each_with_index.map do |row, index|
          row.map { |slot| register(lines, slot, index) }
        end
        lines.each_value { |line| join(line) }
        edges
      end

      def register(lines, slot, top)
        left = slot.column
        right = left + slot.span
        bottom = top + slot.cell.rowspan
        edges = borders(slot.cell)
        register_sides(lines, edges, left...right, top...bottom)
        edges
      end

      def register_sides(lines, edges, columns, rows)
        left = columns.begin
        right = columns.end
        top = rows.begin
        bottom = rows.end
        lines[[:x, left]] << Segment.new(top, bottom, edges, :border_left)
        lines[[:x, right]] << Segment.new(top, bottom, edges, :border_right)
        lines[[:y, top]] << Segment.new(left, right, edges, :border_top)
        lines[[:y, bottom]] << Segment.new(left, right, edges, :border_bottom)
      end

      def borders(cell)
        SIDES.to_h do |side|
          width, pattern, color = cell.edges.fetch(side, [cell.border || 0, "solid"])
          [side, [width, pattern, color || cell.border_color]]
        end
      end

      # One stroke per cell side: split the line only at common endpoints.
      def join(line)
        finish = 0
        groups = line.sort_by(&:start).slice_before do |segment|
          separate = segment.start >= finish
          finish = [finish, segment.finish].max
          separate
        end
        groups.each { |group| resolve_group(group) }
      end

      def resolve_group(group)
        if group.one?
          segment = group.first
          segment.edges[segment.side] = winner(segment.stroke, @style[segment.side])
          return
        end

        shared = shared_edge(group)
        group.each { |segment| segment.edges[segment.side] = shared }
      end

      def shared_edge(group)
        width, pattern, color = group.map(&:stroke).reduce { |first, second| winner(first, second) }
        [width.fdiv(2), pattern, color].freeze
      end

      def winner(first, second)
        [first, second].compact.max_by { |width, pattern, _| [width, pattern == "double" ? 1 : 0] }
      end

      def apply(row, edges)
        row.zip(edges).map do |cell, sides|
          cell.with(edges: sides.freeze, border: nil, border_color: nil, padding: cell.padding || @padding)
        end
      end
    end
  end
end
