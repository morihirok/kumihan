# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "kumihan"
require "support/minimal_true_type"
require "support/pdf_inspection"

require "minitest/autorun"

module Minitest
  class Test
    include PdfInspection

    def fixture_path(*parts)
      File.expand_path(File.join("fixtures", *parts), __dir__)
    end
  end
end
