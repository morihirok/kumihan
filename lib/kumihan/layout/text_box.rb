# frozen_string_literal: true

module Kumihan
  module Layout
    # Measures and wraps text using the advance width of each character.
    class TextBox
      OPENING = "([\uFF08\u300C\u300E\u3010"
      CLOSING = ")]\u3001\u3002\uFF09\u300D\u300F\u3011"

      ALIGNMENT = { "left" => 0, "center" => 0.5, "right" => 1 }.freeze

      attr_reader :width

      Line = Data.define(:text, :width, :x_offset)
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
        @metrics = metrics
        @width = positive_points(width, "Text box width")
        @font_size = positive_points(font_size, "Font size")
        @line_height = positive_points(line_height.nil? ? @font_size * 1.2 : line_height, "Line height")
        @alignment = ALIGNMENT.fetch(align.to_s) { raise Error, "Alignment must be left, center, or right" }
      end

      def layout(value)
        text = value.to_s.encode(Encoding::UTF_8)
        raise Error, "Invalid UTF-8 text" unless text.valid_encoding?

        lines = text.split(/\r\n|\n|\r/, -1).flat_map { |paragraph| wrap(paragraph) }
        Result.new(lines.freeze, @line_height, @font_size)
      rescue EncodingError => e
        raise Error, "Cannot encode text: #{e.message}"
      end

      private

      def positive_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && points.positive?

        raise Error, "#{label} must be a positive finite number"
      end

      def wrap(paragraph)
        return [build_line("", 0.0)] if paragraph.empty?

        split_lines(measure_runs(paragraph)).map do |runs|
          build_line(runs.map(&:first).join, runs.sum(&:last))
        end
      end

      def build_line(text, width)
        offset = [@width - width, 0.0].max * @alignment
        Line.new(text.freeze, width, offset)
      end

      def measure_runs(paragraph)
        # Keep each run together when every internal boundary forbids a line break.
        runs = paragraph.each_char.slice_when do |left, right|
          !OPENING.include?(left) && !CLOSING.include?(right)
        end
        runs.map do |characters|
          text = characters.join
          [text, @metrics.string_width(text, font_size: @font_size)]
        end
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
