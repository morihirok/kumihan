# frozen_string_literal: true

module Kumihan
  module Layout
    # Retain line-specific metrics when headings and ordinary text share a cell.
    class CellFlow
      Block = Data.define(:text, :options, :before, :after) do
        def layout(metrics, width)
          TextBox.new(metrics:, width:, **options).layout(text)
        end

        def baseline(metrics, layout)
          face = options[:bold] ? :bold : :regular
          font = metrics.fetch(face) { metrics.fetch(:regular) }
          font.baseline(font_size: layout.font_size, line_height: layout.line_height)
        end
      end
      Line = Data.define(:text, :width, :x_offset, :segments, :baseline, :advance)

      # The standard paginator can slice these lines without recomputing margins.
      class Result < TextBox::Result
        def baseline_offset(line)
          line.baseline - font_size
        end

        def advance(line)
          line.advance
        end
      end

      def initialize(blocks)
        @blocks = blocks
      end

      def preferred_width(metrics)
        layout(metrics, Float::MAX).lines.map(&:width).max || 0
      end

      def layout(metrics, width)
        previous = 0
        lines = @blocks.flat_map do |block|
          text = block.layout(metrics, width)
          before = [previous, block.before].max
          previous = block.after
          position_lines(text, block.baseline(metrics, text), before, block.equal?(@blocks.last) ? block.after : 0)
        end
        size = @blocks.first.options.fetch(:font_size)
        Result.new(lines.freeze, size, size)
      end

      private

      def position_lines(text, baseline, before, after)
        text.lines.map.with_index do |line, index|
          offset = index.zero? ? before : 0
          height = text.advance(line) + offset
          height += after if index == text.lines.size - 1
          positioned_line(line, baseline + offset + text.baseline_offset(line), height)
        end
      end

      def positioned_line(line, baseline, height)
        Line.new(line.text, line.width, line.x_offset, line.segments, baseline, height)
      end
    end
  end
end
