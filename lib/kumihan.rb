# frozen_string_literal: true

require_relative "kumihan/version"
require_relative "kumihan/cli"
require_relative "kumihan/pdf/writer"

module Kumihan
  class Error < StandardError; end
end
