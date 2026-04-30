# frozen_string_literal: true

require "test_helper"
require_relative "../../examples/phase1"

class KumihanPhase1ExampleTest < Minitest::Test
  def test_generates_phase1_pdf
    output = File.expand_path("../tmp/phase1-example-test.pdf", __dir__)
    FileUtils.rm_f(output)

    Phase1Example.generate(output)

    pdf = File.binread(output)
    assert_pdf_document pdf
    assert_equal 2, pdf_page_count(pdf)
    assert_pdf_stream_includes pdf, 0, "(Kumihan Phase 1) Tj"
    assert_pdf_stream_includes pdf, 1, "(Second page) Tj"
  ensure
    FileUtils.rm_f(output)
  end
end
