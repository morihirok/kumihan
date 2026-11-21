# frozen_string_literal: true

require_relative "text_box"

module Kumihan
  module Layout
    # Measures fixed-width columns before placing each row.
    class TableLayout
      PADDING = 4
      Column = Data.define(:x_offset, :width, :text_box)
      # Text and optional per-cell overrides for table measurement.
      class CellText
        attr_reader :text, :align, :font_size, :line_height, :colspan, :background

        def initialize(text, align, colspan: 1, **style)
          raise Error, "colspan must be a positive integer" unless colspan.is_a?(Integer) && colspan.positive?

          @text = text
          @align = align
          @colspan = colspan
          initialize_style(**style)
          freeze
        end

        private

        def initialize_style(font_size: nil, line_height: nil, background: nil)
          @font_size = font_size
          @line_height = line_height
          @background = background
        end
      end
      Cell = Data.define(:x_offset, :width, :text_layout, :background)
      Row = Data.define(:cells, :y_offset, :height)
      Result = Data.define(:rows, :height, :header)

      def initialize(metrics:, columns:, font_size:)
        raise Error, "Expected at least one table column" if columns.empty?

        @metrics = metrics
        @font_size = font_size
        @columns = build_columns(columns).freeze
      end

      def layout(values, header: nil)
        header_row = measure_row(header, 0) if header
        height = header_row ? header_row.height : 0
        rows = values.map do |values_for_row|
          row = measure_row(values_for_row, height)
          height += row.height
          row
        end
        Result.new(rows.freeze, height, header_row)
      end

      private

      def build_columns(widths)
        x_offset = 0
        widths.map do |value|
          width = column_width(value)
          column = Column.new(x_offset, width, text_box(width))
          x_offset += width
          column
        end
      end

      def column_width(value)
        width = Float(value, exception: false)
        return width if width&.finite? && width > 2 * PADDING

        raise Error, "Table column widths must be finite and greater than #{2 * PADDING} pt"
      end

      def measure_row(values, offset)
        cells = measure_cells(values)
        height = cells.map { |cell| cell_height(cell.text_layout) }.max
        Row.new(cells.freeze, offset, height + (2 * PADDING))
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
        first = columns.first
        width = columns.sum(&:width)
        background = value.background if value.is_a?(CellText)
        Cell.new(first.x_offset, width, layout_cell(first, width, value), background)
      end

      def layout_cell(column, width, value)
        return column.text_box.layout(value) unless value.is_a?(CellText)

        box = text_box(width, align: value.align, font_size: value.font_size || @font_size,
                              line_height: value.line_height)
        box.layout(value.text)
      end

      def text_box(width, **style)
        TextBox.new(metrics: @metrics, font_size: @font_size, width: width - (2 * PADDING), **style)
      end

      def cell_height(text_layout)
        [text_layout.height, text_layout.line_height].max
      end
    end
  end
end
