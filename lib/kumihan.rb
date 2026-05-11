# frozen_string_literal: true

require_relative "kumihan/version"
require_relative "kumihan/cli"
require_relative "kumihan/font/true_type_file"
require_relative "kumihan/font/metrics"
require_relative "kumihan/object_store"
require_relative "kumihan/page"
require_relative "kumihan/writer"

module Kumihan
  class Error < StandardError; end
end
