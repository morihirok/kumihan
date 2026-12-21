# frozen_string_literal: true

require_relative "text_box"

module Kumihan
  module Layout
    # Measures fixed-width columns before placing each row.
    class TableLayout
      PADDING = 4
      Column = Data.define(:x_offset, :width)
      # Text and optional per-cell overrides for table measurement.
      class CellText
        attr_reader :text, :align, :font_size, :line_height, :colspan, :background, :padding, :border, :border_color,
                    :edges, :padding_edges, :valign, :text_style, :min_height

        def initialize(text, align, colspan: 1, **style)
          raise Error, "colspan must be a positive integer" unless colspan.is_a?(Integer) && colspan.positive?

          @text = text
          @align = align
          @colspan = colspan
          @min_height = nonnegative_points(style.delete(:height) || 0)
          @valign = style.delete(:valign) || "top"
          @text_style = style.delete(:text_style) || {}
          initialize_style(**style)
          freeze
        end

        private

        def initialize_style(font_size: nil, line_height: nil, background: nil, **box_style)
          @font_size = font_size
          @line_height = line_height
          @background = background
          initialize_box_style(**box_style)
        end

        def initialize_box_style(padding: nil, padding_edges: {}, **stroke)
          @padding = padding.nil? ? PADDING : nonnegative_points(padding)
          @padding_edges = padding_edges.transform_values { |value| nonnegative_points(value) }.freeze
          initialize_stroke(**stroke)
        end

        def initialize_stroke(border: nil, border_color: nil, edges: {})
          @border = nonnegative_points(border) unless border.nil?
          @border_color = border_color
          @edges = edges.dup.freeze
        end

        def nonnegative_points(value)
          points = Float(value, exception: false)
          return points if points&.finite? && !points.negative?

          raise Error, "Cell padding and border must be nonnegative finite lengths"
        end
      end
      Cell = Data.define(:x_offset, :width, :text_layout, :background, :insets, :border, :border_color, :edges,
                         :valign, :min_height) do
        def minimum_space
          min_height + insets[:top] + insets[:bottom]
        end

        def height
          [text_layout.height, text_layout.line_height, min_height].max + insets[:top] + insets[:bottom]
        end
      end
      Row = Data.define(:cells, :y_offset, :box_height, :gap) do
        def height
          box_height + gap
        end

        def fragments(first_space, space)
          capacities = cells.map { |cell| capacity(cell, first_space) }
          capacities.fill(0) if capacities.min < 1
          slices = cells.zip(capacities).map { |cell, count| split_cell(cell, count, space) }
          Array.new(slices.map(&:length).max) { |index| fragment(slices, index) }
        end

        private

        def fragment(slices, index)
          parts = cells.zip(slices).map do |cell, lines|
            cell.with(min_height: 0, text_layout: cell.text_layout.with(lines: lines.fetch(index, []).freeze))
          end
          with(cells: parts.freeze, box_height: parts.map(&:height).max)
        end

        def capacity(cell, available)
          text = cell.text_layout
          space = available - gap - cell.insets[:top] - cell.insets[:bottom]
          text.capacity(space)
        end

        def split_cell(cell, count, space)
          space -= gap
          raise Error, "Cell height exceeds page space" if cell.minimum_space > space

          cell.text_layout.slices_after(count, space - cell.insets[:top] - cell.insets[:bottom])
        end
      end
      Result = Data.define(:rows, :height, :header, :repeat_header, :top_gap)

      def initialize(metrics:, columns:, font_size:, spacing: [0, 0])
        raise Error, "Expected at least one table column" if columns.empty?

        @metrics = metrics
        @horizontal, @vertical = spacing
        @font_size = font_size
        @columns = build_columns(columns).freeze
      end

      def layout(values, header: nil, repeat_header: true, auto_columns: false)
        return measure_rows(values, header, repeat_header) unless auto_columns

        fitted = fit_columns([header, *values].compact, auto_columns)
        fitted.layout(values, header:, repeat_header:)
      end

      private

      def measure_rows(values, header, repeat_header)
        header_row = measure_row(header, @vertical) if header
        height = @vertical + (header_row ? header_row.height : 0)
        rows = values.map do |values_for_row|
          row = measure_row(values_for_row, height)
          height += row.height
          row
        end
        Result.new(rows.freeze, height, header_row, repeat_header, @vertical)
      end

      def fit_columns(rows, flexible)
        return self if flexible == true && !rectangular?(rows)

        flexible = @columns.each_index.to_a if flexible == true
        scaled = distribute_columns(rows, flexible)
        return self unless scaled

        TableLayout.new(metrics: @metrics, columns: scaled, font_size: @font_size, spacing: [@horizontal, @vertical])
      end

      def distribute_columns(rows, flexible)
        widths = @columns.map(&:width)
        available = widths.values_at(*flexible).sum
        preferred = preferred_widths(rows).values_at(*flexible)
        total = preferred.sum
        return if total > available || preferred.any?(&:zero?)

        flexible.zip(preferred) { |index, width| widths[index] = width * available.fdiv(total) }
        widths
      end

      def rectangular?(rows)
        !rows.empty? && rows.all? { |row| row.size == @columns.size }
      end

      def preferred_widths(rows)
        widths = Array.new(@columns.size, 0)
        rows.each do |row|
          index = 0
          row.each do |cell|
            span = cell.is_a?(CellText) ? cell.colspan : 1
            widths[index] = [widths[index], preferred_width(cell)].max if span == 1 && index < widths.size
            index += span
          end
        end
        widths
      end

      def preferred_width(value)
        value = CellText.new(value, :left) unless value.is_a?(CellText)
        insets = cell_insets(value)
        # Measure explicit lines without wrapping or alignment offsets.
        box = TextBox.new(metrics: @metrics, width: Float::MAX, font_size: value.font_size || @font_size,
                          **value.text_style)
        width = box.layout(value.text).lines.map(&:width).max || 0
        width + insets[:left] + insets[:right]
      end

      def build_columns(widths)
        x_offset = @horizontal
        widths.map do |value|
          width = column_width(value)
          column = Column.new(x_offset, width)
          x_offset += width + @horizontal
          column
        end
      end

      def column_width(value)
        width = Float(value, exception: false)
        return width if width&.finite? && width.positive?

        raise Error, "Table column widths must be positive finite lengths"
      end

      def measure_row(values, offset)
        cells = measure_cells(values)
        Row.new(cells.freeze, offset, cells.map(&:height).max, @vertical)
      end

      def measure_cells(values)
        spans = values.map { |value| value.is_a?(CellText) ? value.colspan : 1 }
        raise Error, "Table rows must cover #{@columns.length} columns" unless spans.sum == @columns.length

        column_index = 0
        values.zip(spans).map do |value, span|
          columns = @columns.slice(column_index, span)
          column_index += span
          measure_cell(columns, value)
        end
      end

      def measure_cell(columns, value)
        value = CellText.new(value, :left) unless value.is_a?(CellText)
        width = columns.sum(&:width) + ((columns.size - 1) * @horizontal)
        insets = cell_insets(value)
        text = layout_cell(width - insets[:left] - insets[:right], value)
        build_cell(columns.first.x_offset, width, text, value, insets)
      end

      def build_cell(offset, width, text, value, insets)
        Cell.new(offset, width, text, value.background, insets, value.border, value.border_color,
                 value.edges, value.valign, value.min_height)
      end

      def cell_insets(value)
        %i[top right bottom left].to_h do |side|
          width = value.edges.fetch(:"border_#{side}", [value.border || 0]).first
          [side, value.padding_edges.fetch(:"padding_#{side}", value.padding) + width]
        end.freeze
      end

      def layout_cell(width, value)
        raise Error, "Table cell has no content width after padding and border" unless width.positive?

        box = TextBox.new(metrics: @metrics, width:, align: value.align, font_size: value.font_size || @font_size,
                          line_height: value.line_height, **value.text_style)
        layout = box.layout(value.text)
        validate_lines(layout, width)
        layout
      end

      def validate_lines(layout, width)
        return unless layout.lines.any? { |line| line.x_offset + line.width - width > 1e-9 }

        raise Error, "Table cell text exceeds the cell content width"
      end
    end
  end
end
