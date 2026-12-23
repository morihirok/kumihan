# frozen_string_literal: true

module Kumihan
  module Layout
    # Prefer complete rows. A single oversized row may itself cross the cut.
    class RowGroupSplitter
      def initialize(rows)
        @rows = rows
        @gap = rows.first.gap
        @resolver = RowHeightResolver.new(gap: @gap)
      end

      def sections(breaks)
        [0, *breaks, @rows.size].each_cons(2).map do |start, limit|
          cut(limit - start, nil).rows.dup
        end
      end

      def split(first_space, space, first_limit: space)
        pages = []
        available = first_space
        until @rows.empty?
          count, height = page_cut(available, pages.empty? ? first_limit : space)
          pages << cut(count, height)
          available = space
        end
        pages
      end

      private

      def page_cut(available, space)
        count = complete_rows(available)
        return [count, available] if count.positive?

        if available < space && (@rows.first.height <= space || !can_split_first?(available))
          return page_cut(space, space)
        end
        raise Error, "Not enough page space for a table line" unless can_split_first?(available)

        [0, available]
      end

      def complete_rows(available)
        count = 0
        @rows.each do |row|
          break if row.height > available + 1e-9

          available -= row.height
          count += 1
        end
        count
      end

      def can_split_first?(available)
        raise Error, "Cannot split a row containing a nested table" if @rows.first.cells.any?(&:nested_table?)

        @rows.first.cells.any? do |cell|
          text = cell.text_layout
          text.capacity(available - @gap - cell.insets[:top]).positive? && text.lines.size > 1
        end
      end

      def cut(count, available)
        @pending = []
        @inside = count.zero?
        head = @rows.take([count, 1].max)
        head[0] = head.first.with(box_height: available - @gap) if @inside
        rows = head.each_index.map { |index| fragment(head, index) }
        carry_forward(count)
        TableLayout::RowGroup.new(rows.freeze)
      end

      def fragment(head, index)
        row = head[index]
        count = head.size - index
        height = head.last.y_offset + head.last.box_height - row.y_offset
        cells = row.cells.filter_map { |cell| split_cell(cell, count, height) }
        row.with(cells: cells.freeze)
      end

      def split_cell(cell, count, height)
        return cell if !@inside && cell.rowspan <= count
        raise Error, "Cannot split a nested table across pages" if cell.nested_table?

        first, rest = height.positive? ? CellFragment.new(cell).split(height) : [nil, cell]
        remaining = @inside ? cell.rowspan : cell.rowspan - count
        @pending << rest.with(rowspan: remaining, span_height: nil)
        first&.with(rowspan: count, span_height: height)
      end

      def carry_forward(count)
        tail = @rows.drop(count).map(&:cells)
        unless @pending.empty?
          first = @inside ? [] : tail.first
          tail[0] = (@pending + first).sort_by(&:x_offset).freeze
        end
        @rows = @resolver.remeasure(tail)
      end
    end

    # Padding and horizontal strokes belong to the outer ends of the cell.
    class CellFragment
      def initialize(cell)
        @cell = cell
        # The implicit PDF rectangle uses a one-point stroke. Once a side
        # is omitted the writer draws individual edges instead.
        @border = cell.edges.empty? && cell.border.nil? ? 1 : cell.border
      end

      def split(height)
        text = @cell.text_layout
        count = text.capacity(height - @cell.insets[:top])
        [part(text.lines.take(count), :bottom), part(text.lines.drop(count), :top)]
      end

      private

      def part(lines, side)
        text = @cell.text_layout.with(lines: lines.freeze)
        insets = @cell.insets.merge(side => 0).freeze
        edges = @cell.edges.merge("border_#{side}": [0, "solid"].freeze).freeze
        @cell.with(text_layout: text, border: @border, edges:, insets:, min_height: 0, valign: "top")
      end
    end
  end
end
