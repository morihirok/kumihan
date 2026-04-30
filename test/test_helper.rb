# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "kumihan"
require "support/pdf_inspection"

require "minitest/autorun"

module Minitest
  class Test
    include PdfInspection
  end
end
