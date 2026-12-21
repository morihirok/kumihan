# frozen_string_literal: true

module Kumihan
  module Layout
    InlineSpan = Data.define(:text, :face, :scale)
    InlineImage = Data.define(:source, :width, :size, :max_ratio) do
      def text
        "\uFFFC"
      end

      def fit(available)
        return self unless max_ratio && width > available * max_ratio

        limit = available * max_ratio
        with(width: limit, size: size * limit / width)
      end
    end

    InlineUnit = Data.define(:spans) do
      def text
        spans.map(&:text).join
      end
    end

    # Each string or styled unit in a line is indivisible during automatic wrapping.
    InlineText = Data.define(:lines) do
      def to_s
        lines.map { |line| line.map { |unit| unit.is_a?(String) ? unit : unit.text }.join }.join("\n")
      end

      def empty?
        lines.empty?
      end
    end
  end
end
