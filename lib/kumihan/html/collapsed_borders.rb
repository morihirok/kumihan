# frozen_string_literal: true

module Kumihan
  module Html
    # Split interior strokes between neighboring cells so layout and painting
    # use the same shared width. Keep perimeter strokes inside the table.
    class CollapsedBorders
      SIDES = %i[border_top border_right border_bottom border_left].freeze

      def initialize(style, policy, zoom)
        @padding = Length::UNITS.fetch("px") * zoom
        @style = style
        @policy = policy
      end

      def resolve(rows)
        unless matching_spans?(rows)
          @policy.unsupported("Collapsed borders require matching column spans across rows")
          return rows
        end

        grid = rows.map { |row| row.map { |cell| borders(cell) } }
        grid.each { |row| join(row, :border_left, :border_right) }
        grid.transpose.each { |column| join(column, :border_top, :border_bottom) }
        rows.zip(grid).map { |row, edges| apply(row, edges) }
      end

      private

      def matching_spans?(rows)
        spans = rows.first.map(&:colspan)
        rows.all? { |row| row.map(&:colspan) == spans }
      end

      def borders(cell)
        SIDES.to_h do |side|
          width, pattern, color = cell.edges.fetch(side, [cell.border || 0, "solid"])
          [side, [width, pattern, color || cell.border_color]]
        end
      end

      def join(line, start, finish)
        perimeter(line.first, start)
        perimeter(line.last, finish)
        line.each_cons(2) do |before, after|
          before[finish] = after[start] = shared_edge(before[finish], after[start])
        end
      end

      def perimeter(cell, side)
        cell[side] = winner(cell[side], @style[side])
      end

      def shared_edge(first, second)
        width, pattern, color = winner(first, second)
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
