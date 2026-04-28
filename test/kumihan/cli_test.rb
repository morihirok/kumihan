# frozen_string_literal: true

require "stringio"
require "test_helper"

class KumihanCLITest < Minitest::Test
  def test_writes_pdf_file
    output = File.expand_path("../tmp/cli-test.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "CLI Output")

    assert_equal 0, result[:status]
    assert_empty result[:stderr]
    assert_includes result[:stdout], "Wrote #{output}"

    assert_pdf_includes(output, "(CLI Output) Tj")
  ensure
    FileUtils.rm_f(output)
  end

  def test_help_option_writes_help_without_pdf
    result = run_cli("--help")

    assert_equal 0, result[:status]
    assert_empty result[:stderr]
    assert_includes result[:stdout], "Usage:"
    assert_includes result[:stdout], "kumihan [OUTPUT] [options]"
  end

  def test_debug_shapes_option_draws_line_and_rectangle
    output = File.expand_path("../tmp/cli-debug-shapes.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--debug-shapes")

    assert_equal 0, result[:status]
    assert_pdf_includes_all(output, debug_shape_commands)
  ensure
    FileUtils.rm_f(output)
  end

  def test_second_page_option_adds_page
    output = File.expand_path("../tmp/cli-second-page.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "First", "--second-page", "Second")

    assert_equal 0, result[:status]
    assert_pdf_includes(output, "/Count 2")
    assert_pdf_includes(output, "(First) Tj")
    assert_pdf_includes(output, "(Second) Tj")
  ensure
    FileUtils.rm_f(output)
  end

  private

  def run_cli(*arguments)
    stdout = StringIO.new
    stderr = StringIO.new
    status = Kumihan::CLI.new(stdout:, stderr:).run(arguments)

    { status:, stdout: stdout.string, stderr: stderr.string }
  end

  def assert_pdf_includes(output, text)
    pdf = File.binread(output)

    assert pdf.start_with?("%PDF-")
    assert_includes pdf, text
  end

  def assert_pdf_includes_all(output, texts)
    texts.each { |text| assert_pdf_includes(output, text) }
  end

  def debug_shape_commands
    [
      "0.9 0.95 1 rg",
      "68 710 240 28 re f",
      "2 w",
      "0.1 0.3 0.8 RG",
      "72 700 m 300 700 l S",
      "72 620 200 50 re S"
    ]
  end
end
