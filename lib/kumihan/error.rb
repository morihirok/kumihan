# frozen_string_literal: true

module Kumihan
  class Error < StandardError; end

  # Only horizontal layout failures are eligible for a smaller-scale retry.
  class WidthOverflow < Error; end
end
