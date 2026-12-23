# frozen_string_literal: true

require_relative "text_box"
require_relative "cell_flow"
require_relative "table_grid"
require_relative "column_width_resolver"
require_relative "row_height_resolver"
require_relative "row_group_splitter"

module Kumihan
  module Layout
    # Measure cell contents after column allocation and before row placement.
    class TableLayout
      PADDING = 4
      def self.insets(value, padding: value.padding)
        %i[top right bottom left].to_h do |side|
          width = value.edges.fetch(:"border_#{side}", [value.border || 0]).first
          [side, value.padding_edges.fetch(:"padding_#{side}", padding) + width]
        end.freeze
      end

      Column = Data.define(:x_offset, :width)
      # Nested blocks can only be measured after the outer columns have been allocated.
      DeferredContent = Data.define(:preferred_width, :measure)
      # Text and optional per-cell overrides for table measurement.
      class CellText
        attr_reader :text, :align, :font_size, :line_height, :colspan, :background, :padding, :border, :border_color,
                    :edges, :padding_edges, :valign, :text_style, :min_height, :rowspan

        def initialize(text, align, colspan: 1, rowspan: 1, **style)
          @text = text
          @align = align
          @colspan = positive_span(colspan, "colspan")
          @rowspan = positive_span(rowspan, "rowspan")
          @min_height = nonnegative_points(style.delete(:height) || 0)
          @valign = style.delete(:valign) || "top"
          @text_style = style.delete(:text_style) || {}
          initialize_style(**style)
          freeze
        end

        private

        def positive_span(value, name)
          return value if value.is_a?(Integer) && value.positive?

          raise Error, "#{name} must be a positive integer"
        end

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
                         :valign, :min_height, :rowspan, :span_height) do
        def minimum_space
          min_height + insets[:top] + insets[:bottom]
        end

        def intrinsic_height
          content = nested_table? ? text_layout.height : [text_layout.height, text_layout.line_height].max
          content + insets[:top] + insets[:bottom]
        end

        def nested_table?
          text_layout.is_a?(Result)
        end

        def height
          [intrinsic_height, minimum_space].max
        end
      end
      Row = Data.define(:cells, :y_offset, :box_height, :gap, :break_before) do
        def self.measured(cells, offset, gap)
          new(cells.freeze, offset, cells.map(&:height).max, gap, false)
        end

        def height
          box_height + gap
        end

        def fragments(first_space, space, first_limit: space)
          RowGroupSplitter.new([self]).split(first_space, space, first_limit:)
        end
      end
      RowGroup = Data.define(:rows) do
        def break_before
          rows.first.break_before
        end

        def fragments(first_space, space, first_limit: space)
          RowGroupSplitter.new(rows).split(first_space, space, first_limit:)
        end

        def height
          rows.sum(&:height)
        end

        def cells
          rows.flat_map(&:cells)
        end
      end
      Result = Data.define(:rows, :height, :header, :repeat_header, :top_gap, :footer)

      def initialize(metrics:, columns:, font_size:, spacing: [0, 0])
        @metrics = metrics
        @horizontal, vertical = spacing
        @font_size = font_size
        @column_count = columns.size
        @widths = ColumnWidthResolver.new(columns, gap: @horizontal)
        @heights = RowHeightResolver.new(gap: vertical)
      end

      def layout(values, header: nil, headers: nil, auto_columns: false, **pagination)
        headers ||= [header].compact
        rows = headers + values
        grid = TableGrid.new(rows, column_count: @column_count) do |value|
          value.is_a?(CellText) ? value : CellText.new(value, :left)
        end
        columns = @widths.resolve(grid, flexible: auto_columns) { |cell| preferred_width(cell) }
        cells = measure_cells(grid, columns)
        @heights.resolve(cells, header_count: headers.size, **pagination)
      end

      private

      def measure_cells(grid, columns)
        grid.rows.map do |slots|
          slots.map { |slot| measure_cell(columns.slice(slot.column, slot.span), slot.cell) }
        end
      end

      def preferred_width(value)
        insets = TableLayout.insets(value)
        preferred_content_width(value) + insets[:left] + insets[:right]
      end

      def preferred_content_width(value)
        return value.text.preferred_width if value.text.is_a?(DeferredContent)
        return value.text.preferred_width(@metrics) if value.text.is_a?(CellFlow)

        # Measure explicit lines without wrapping or alignment offsets.
        box = TextBox.new(metrics: @metrics, width: Float::MAX, font_size: value.font_size || @font_size,
                          **value.text_style)
        box.layout(value.text).lines.map(&:width).max || 0
      end

      def measure_cell(columns, value)
        width = columns.sum(&:width) + ((columns.size - 1) * @horizontal)
        insets = TableLayout.insets(value)
        text = layout_cell(width - insets[:left] - insets[:right], value)
        build_cell(columns.first.x_offset, width, text, value, insets)
      end

      def build_cell(offset, width, text, value, insets)
        Cell.new(offset, width, text, value.background, insets, value.border, value.border_color,
                 value.edges, value.valign, value.min_height, value.rowspan, nil)
      end

      def layout_cell(width, value)
        raise Error, "Table cell has no content width after padding and border" unless width.positive?
        return value.text.measure.call(width) if value.text.is_a?(DeferredContent)

        layout = measure_content(width, value)
        validate_lines(layout, width)
        layout
      end

      def measure_content(width, value)
        return value.text.layout(@metrics, width) if value.text.is_a?(CellFlow)

        box = TextBox.new(metrics: @metrics, width:, align: value.align, font_size: value.font_size || @font_size,
                          line_height: value.line_height, **value.text_style)
        box.layout(value.text)
      end

      def validate_lines(layout, width)
        return unless layout.lines.any? { |line| line.x_offset + line.width - width > 1e-9 }

        raise Error, "Table cell text exceeds the cell content width"
      end
    end
  end
end
