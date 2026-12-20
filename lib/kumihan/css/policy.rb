# frozen_string_literal: true

module Kumihan
  module Css
    Warning = Data.define(:message)

    # A per-render policy: only explicitly unsupported CSS is recoverable.
    class Policy
      DEFAULT = :raise
      MODES = %i[raise warn ignore].freeze

      def initialize(unsupported_css: DEFAULT, on_warning: nil)
        raise Error, "unsupported_css must be :raise, :warn or :ignore" unless MODES.include?(unsupported_css)
        raise Error, "on_warning must be callable" unless on_warning.nil? || on_warning.respond_to?(:call)

        @mode = unsupported_css
        @notify = on_warning || ->(warning) { warn warning.message }
      end

      def unsupported(message)
        case @mode
        when :raise then raise Error, message
        when :warn then @notify.call(Warning.new(message.freeze))
        end
      end

      def filter(style, allowed, label)
        rejected = style.keys - allowed
        return style if rejected.empty?

        rejected.delete_if { |key| neutral_spacing?(key, style[key]) }
        names = rejected.map { |key| key.to_s.tr("_", "-") }
        unsupported("Unsupported CSS properties on #{label}: #{names.join(", ")}") unless names.empty?
        style.slice(*allowed).freeze
      end

      private

      def neutral_spacing?(key, value)
        value.is_a?(Numeric) && value.zero? && Declarations::SPACING_KEYS.value?(key)
      end
    end
  end
end
