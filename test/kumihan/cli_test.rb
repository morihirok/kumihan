# frozen_string_literal: true

require "stringio"
require "tmpdir"
require "test_helper"

class KumihanCLITest < Minitest::Test
  def test_writes_pdf_file
    output = File.expand_path("../tmp/cli-test.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "CLI Output")

    assert_equal 0, result[:status]
    assert_empty result[:stderr]
    assert_includes result[:stdout], "Wrote #{output}"

    assert_pdf_file_includes(output, "(CLI Output) Tj")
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
    debug_shape_commands.each { |command| assert_pdf_file_includes(output, command) }
  ensure
    FileUtils.rm_f(output)
  end

  def test_second_page_option_adds_page
    output = File.expand_path("../tmp/cli-second-page.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "First", "--second-page", "Second")

    assert_equal 0, result[:status]
    pdf = File.binread(output)
    assert_equal 2, pdf_page_count(pdf)
    assert_pdf_stream_includes pdf, 0, "(First) Tj"
    assert_pdf_stream_includes pdf, 1, "(Second) Tj"
  ensure
    FileUtils.rm_f(output)
  end

  def test_font_option_writes_japanese_text
    Dir.mktmpdir do |dir|
      output = File.join(dir, "japanese.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "<000100020003> Tj")
    end
  end

  def test_reports_a_missing_glyph_without_writing_a_pdf
    Dir.mktmpdir do |dir|
      output = File.join(dir, "missing-glyph.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u2603")

      assert_equal 1, result[:status]
      assert_includes result[:stderr], "U+2603"
      refute_path_exists output
    end
  end

  private

  def japanese_font
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end

  def run_cli(*arguments)
    stdout = StringIO.new
    stderr = StringIO.new
    status = Kumihan::CLI.new(stdout:, stderr:).run(arguments)

    { status:, stdout: stdout.string, stderr: stderr.string }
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
