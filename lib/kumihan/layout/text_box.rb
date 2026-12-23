# frozen_string_literal: true

require_relative "inline_text"

module Kumihan
  module Layout
    # Measures and wraps text using the advance width of each character.
    class TextBox
      OPENING = "([\uFF08\u300C\u300E\u3010"
      CLOSING = ")]\u3001\u3002\uFF09\u300D\u300F\u3011"

      SEPARATORS = { "," => /[0-9]/, "." => /[0-9]/, "/" => /[a-z0-9]/i }.freeze
      ALIGNMENT = { "left" => 0, "center" => 0.5, "right" => 1 }.freeze

      attr_reader :width

      Segment = Data.define(:text, :face, :width, :size, :color, :spacing, :underline) do
        def underline_width
          width if underline
        end
      end
      Line = Data.define(:text, :width, :x_offset, :segments)
      Result = Data.define(:lines, :line_height, :font_size) do
        def height
          return 0 if lines.empty?

          lines.sum { |line| advance(line) } + height_adjustment
        end

        def baseline_offset(line)
          [(line.segments.map(&:size).max || font_size) - font_size, 0].max
        end

        def advance(line)
          line_height + (baseline_offset(line) * 1.2)
        end

        def capacity(available)
          remaining = available - height_adjustment + 1e-9
          lines.each_with_index do |line, index|
            remaining -= advance(line)
            return index if remaining.negative?
          end
          lines.length
        end

        def slices_after(count, available)
          rest = page_slices(lines.drop(count), available)
          count.zero? ? rest : rest.unshift(lines.first(count))
        end

        def page_slices(remaining, available)
          limit = available - height_adjustment + 1e-9
          used = 0
          remaining.slice_before do |line|
            height = advance(line)
            raise Error, "Line exceeds available height" if height > limit

            used += height
            next false if used <= limit

            used = height
            true
          end.to_a
        end

        def height_adjustment
          [font_size - line_height, 0].max
        end
      end

      def initialize(metrics:, width:, font_size:, line_height: nil, **style)
        align = style.fetch(:align, :left)
        initialize_text_style(style)
        @metrics = metrics.is_a?(Hash) ? metrics : { regular: metrics }
        @width = positive_points(width, "Text box width")
        @font_size = positive_points(font_size, "Font size")
        @line_height = positive_points(line_height.nil? ? @font_size * 1.2 : line_height, "Line height")
        @alignment = ALIGNMENT.fetch(align.to_s) { raise Error, "Alignment must be left, center, or right" }
      end

      def layout(value)
        lines = value.is_a?(InlineText) ? value.lines : plain_lines(value)
        result(lines.flat_map.with_index { |line, i| wrap(line, i == lines.size - 1) })
      rescue EncodingError => e
        raise Error, "Cannot encode text: #{e.message}"
      end

      def minimum_width(value)
        lines = value.is_a?(InlineText) ? value.lines : plain_lines(value)
        lines.map { |line| measure_runs(line).map(&:last).max || 0 }.max || 0
      end

      private

      def initialize_text_style(style)
        @color = style[:color]
        @list_marker = style[:list_marker]
        @inline_end = style[:inline_end]
        @collapse_spaces = style[:collapse_spaces] || @inline_end
        @bold = style[:bold]
        @spacing = style.fetch(:letter_spacing, 0)
        @break_all = style[:word_break] == "break-all"
        @word_limit = style[:word_limit] unless %w[anywhere break-word].include?(style[:overflow_wrap])
      end

      def plain_lines(value)
        text = value.to_s.encode(Encoding::UTF_8)
        raise Error, "Invalid UTF-8 text" unless text.valid_encoding?

        text.split(/\r\n|\n|\r/, -1).map(&:each_char)
      end

      def result(lines)
        lines[0] = marked_line(lines.first) if @list_marker && !lines.empty?
        Result.new(lines.freeze, @line_height, @font_size)
      end

      def marked_line(line)
        marker = measure_segment("\u2022", :regular).with(width: @font_size)
        line.with(x_offset: line.x_offset - marker.width, width: line.width + marker.width,
                  segments: [marker, *line.segments].freeze)
      end

      def positive_points(value, label)
        points = Float(value, exception: false)
        return points if points&.finite? && points.positive?

        raise Error, "#{label} must be a positive finite number"
      end

      def wrap(units, final)
        runs = measure_runs(units)
        return [build_line([], 0.0)] if runs.empty?

        runs.last[1] += @inline_end if final && @inline_end
        split_lines(runs).filter_map { |group| line_from_runs(group) }
      end

      def line_from_runs(group)
        if @collapse_spaces
          group.shift while space_run?(group.first)
          group.pop while space_run?(group.last)
          return if group.empty?
        end
        build_line(group.flat_map(&:first), group.sum(&:last))
      end

      def space_run?(run)
        run&.first&.one? && run.first.first.text == " "
      end

      def build_line(segments, width)
        offset = [@width - width, 0.0].max * @alignment
        grouped = merge_segments(segments)
        Line.new(grouped.map(&:text).join.freeze, width, offset, grouped.freeze)
      end

      def merge_segments(segments)
        groups = segments.chunk { |segment| segment.is_a?(InlineImage) ? :_alone : segment_style(segment) }
        groups.map do |key, run|
          next run.first if key == :_alone

          run.first.with(text: run.map(&:text).join.freeze, width: run.sum(&:width))
        end
      end

      def segment_style(segment)
        [segment.face, segment.size, segment.underline, segment.color]
      end

      def measure_runs(units)
        pieces = units.flat_map { |unit| measured_parts(unit) }
        runs = punctuation_runs(pieces)
        return runs.map { |run| measured_run(run) } if @break_all

        pack_words(runs)
      end

      def pack_words(runs)
        packed = []
        start = 0
        (1..runs.size).each do |boundary|
          next if boundary < runs.size && word_boundary_locked?(runs, boundary)

          packed.concat(pack_word(runs[start...boundary]))
          start = boundary
        end
        packed
      end

      def punctuation_runs(pieces)
        groups = pieces.chunk_while do |left, right|
          OPENING.include?(left.last.text[-1]) || CLOSING.include?(right.first.text[0])
        end
        groups.map { |group| group.one? ? group.first : group.flatten(1) }
      end

      def word_boundary_locked?(runs, index)
        left = runs[index - 1].last.text[-1]
        right = runs[index].first.text[0]
        return true if left.match?(/[a-z0-9]/i) && right.match?(/[a-z0-9-]/i)

        internal_separator?(runs, index - 1) || internal_separator?(runs, index)
      end

      def internal_separator?(runs, index)
        return false unless index.positive? && index + 1 < runs.length

        pattern = SEPARATORS[runs[index].first.text]
        return false unless pattern

        surrounded_by?(runs[index - 1], runs[index + 1], pattern)
      end

      def surrounded_by?(left, right, pattern)
        left.last.text[-1].match?(pattern) && right.first.text[0].match?(pattern)
      end

      def measured_run(segments)
        [segments, segments.sum(&:width)]
      end

      def pack_word(word)
        segments = word.one? ? word.first : word.flatten(1)
        width = segments.sum(&:width)
        return [[segments, width]] unless exceeds_width?(width)
        return [[segments, width]] if @word_limit && width <= @word_limit

        word.map { |run| measured_run(run) }
      end

      def measured_parts(unit)
        return [[unit.fit(@width)]] if unit.is_a?(InlineImage)

        measured_text_parts(unit)
      end

      def measured_text_parts(unit)
        segments = measure_unit(unit)
        return [segments] if unit.is_a?(String) && unit.size == 1
        return [segments] unless exceeds_width?(segments.sum(&:width))

        segments.flat_map do |segment|
          segment.text.each_char.map do |char|
            [segment_for(char, segment.face, segment.size, segment.underline, segment.color)]
          end
        end
      end

      def measure_unit(unit)
        return [measure_segment(unit, :regular)] if unit.is_a?(String)

        unit.spans.map do |span|
          measure_segment(span.text, span.face, scale: span.scale, underline: span.underline, color: span.color)
        end
      end

      def measure_segment(text, face, scale: 1.0, underline: false, color: nil)
        face = :bold if @bold && face == :regular
        segment_for(text, face, @font_size * scale, underline, color || @color)
      end

      def segment_for(text, face, size, underline, color)
        metrics = @metrics.fetch(face) { @metrics.fetch(:regular) }
        advance = metrics.string_width(text, font_size: size) + (text.length * @spacing)
        Segment.new(text, face, advance, size, color, @spacing, underline)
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
