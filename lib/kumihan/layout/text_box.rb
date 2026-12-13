# frozen_string_literal: true

require_relative "inline_text"

module Kumihan
  module Layout
    # Measures and wraps text using the advance width of each character.
    class TextBox
      OPENING = "([\uFF08\u300C\u300E\u3010"
      CLOSING = ")]\u3001\u3002\uFF09\u300D\u300F\u3011"

      ALIGNMENT = { "left" => 0, "center" => 0.5, "right" => 1 }.freeze

      attr_reader :width

      Segment = Data.define(:text, :face, :width, :size)
      Line = Data.define(:text, :width, :x_offset, :segments)
      Result = Data.define(:lines, :line_height, :font_size) do
        def height
          return 0 if lines.empty?

          (lines.length * line_height) + height_adjustment
        end

        def height_adjustment
          [font_size - line_height, 0].max
        end
      end

      def initialize(metrics:, width:, font_size:, line_height: nil, align: :left)
        @metrics = metrics.is_a?(Hash) ? metrics : { regular: metrics }
        @width = positive_points(width, "Text box width")
        @font_size = positive_points(font_size, "Font size")
        @line_height = positive_points(line_height.nil? ? @font_size * 1.2 : line_height, "Line height")
        @alignment = ALIGNMENT.fetch(align.to_s) { raise Error, "Alignment must be left, center, or right" }
      end

      def layout(value)
        return result(value.lines.flat_map { |line| wrap(line) }) if value.is_a?(InlineText)

        result(plain_lines(value))
      rescue EncodingError => e
        raise Error, "Cannot encode text: #{e.message}"
      end

      private

      def plain_lines(value)
        text = value.to_s.encode(Encoding::UTF_8)
        raise Error, "Invalid UTF-8 text" unless text.valid_encoding?

        text.split(/\r\n|\n|\r/, -1).flat_map { |paragraph| wrap(paragraph.each_char) }
      end

      def result(lines)
        Result.new(lines.freeze, @line_height, @font_size)
      end

      def positive_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && points.positive?

        raise Error, "#{label} must be a positive finite number"
      end

      def wrap(units)
        runs = measure_runs(units)
        return [build_line([], 0.0)] if runs.empty?

        split_lines(runs).map do |runs|
          build_line(runs.flat_map(&:first), runs.sum(&:last))
        end
      end

      def build_line(segments, width)
        offset = [@width - width, 0.0].max * @alignment
        grouped = merge_segments(segments)
        Line.new(grouped.map(&:text).join.freeze, width, offset, grouped.freeze)
      end

      def merge_segments(segments)
        segments.chunk { |segment| [segment.face, segment.size] }.map do |(face, size), run|
          Segment.new(run.map(&:text).join.freeze, face, run.sum(&:width), size)
        end
      end

      def measure_runs(units)
        # Keep each run together when every internal boundary forbids a line break.
        runs = units.slice_when do |left, right|
          !OPENING.include?(unit_text(left)[-1]) && !CLOSING.include?(unit_text(right)[0])
        end
        runs.map { |run| measure_run(run) }
      end

      def measure_run(units)
        segments = units.flat_map { |unit| measure_unit(unit) }
        width = segments.sum(&:width)
        if exceeds_width?(width) && units.any? { |unit| unit_text(unit).length > 1 }
          raise Error, "Unbreakable text exceeds the available width"
        end

        [segments, width]
      end

      def unit_text(unit)
        unit.is_a?(String) ? unit : unit.text
      end

      def measure_unit(unit)
        return [measure_segment(unit, :regular)] if unit.is_a?(String)

        unit.spans.map { |span| measure_segment(span.text, span.face, scale: span.scale) }
      end

      def measure_segment(text, face, scale: 1.0)
        face = :regular unless @metrics.key?(face)
        size = @font_size * scale
        Segment.new(text, face, @metrics.fetch(face).string_width(text, font_size: size), size)
      end

      def split_lines(runs)
        width = nil
        runs.slice_before do |_text, advance|
          next_width = (width || 0.0) + advance
          break_here = width && exceeds_width?(next_width)
          width = break_here ? advance : next_width
          break_here
        end
      end

      def exceeds_width?(width)
        width > @width && (width - @width) > @width * 1e-12
      end
    end
  end
end
