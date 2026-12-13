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
                    :edges, :padding_edges

        def initialize(text, align, colspan: 1, **style)
          raise Error, "colspan must be a positive integer" unless colspan.is_a?(Integer) && colspan.positive?

          @text = text
          @align = align
          @colspan = colspan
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
      Cell = Data.define(:x_offset, :width, :text_layout, :background, :insets, :border, :border_color, :edges) do
        def height
          [text_layout.height, text_layout.line_height].max + insets[:top] + insets[:bottom]
        end
      end
      Row = Data.define(:cells, :y_offset, :height)
      Result = Data.define(:rows, :height, :header, :repeat_header)

      def initialize(metrics:, columns:, font_size:)
        raise Error, "Expected at least one table column" if columns.empty?

        @metrics = metrics
        @font_size = font_size
        @columns = build_columns(columns).freeze
      end

      def layout(values, header: nil, repeat_header: true)
        header_row = measure_row(header, 0) if header
        height = header_row ? header_row.height : 0
        rows = values.map do |values_for_row|
          row = measure_row(values_for_row, height)
          height += row.height
          row
        end
        Result.new(rows.freeze, height, header_row, repeat_header)
      end

      private

      def build_columns(widths)
        x_offset = 0
        widths.map do |value|
          width = column_width(value)
          column = Column.new(x_offset, width)
          x_offset += width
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
        Row.new(cells.freeze, offset, cells.map(&:height).max)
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
        width = columns.sum(&:width)
        insets = cell_insets(value)
        text = layout_cell(width - insets[:left] - insets[:right], value)
        Cell.new(columns.first.x_offset, width, text, value.background, insets, value.border, value.border_color,
                 value.edges)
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
                          line_height: value.line_height)
        layout = box.layout(value.text)
        if layout.lines.any? { |line| line.x_offset + line.width - width > 1e-9 }
          raise Error, "Table cell text exceeds the cell content width"
        end

        layout
      end
    end
  end
end
