# frozen_string_literal: true

module Kumihan
  module Layout
    InlineSpan = Data.define(:text, :face, :scale)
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
        lines.empty? || lines == [[]]
      end
    end
  end
end
