# frozen_string_literal: true

module Kumihan
  module Layout
    InlineSpan = Data.define(:text, :face, :scale, :underline, :color) do
      def initialize(text:, face:, scale:, underline: false, color: nil)
        super
      end
    end
    InlineImage = Data.define(:source, :width, :size, :max_ratio) do
      def text
        "\uFFFC"
      end

      def fit(available)
        return self unless max_ratio && width > available * max_ratio

        limit = available * max_ratio
        with(width: limit, size: size * limit / width)
      end

      def block_layout(available)
        image = fit(available)
        raise Error, "Block image exceeds the cell width" if image.width > available + 1e-9

        line = TextBox::Line.new(text, image.width, 0, [image].freeze)
        TextBox::Result.new([line].freeze, image.size, image.size)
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
