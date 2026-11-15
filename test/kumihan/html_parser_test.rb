# frozen_string_literal: true

require "test_helper"

class KumihanHtmlParserTest < Minitest::Test
  def test_reads_nested_text_and_explicit_line_breaks
    blocks = parser.parse("<div><h1>A &amp; B</h1><p>One <span>two</span><br />three</p></div>")

    assert_equal %w[h1 p], blocks.map(&:tag)
    assert_equal ["A & B", "One two\nthree"], blocks.map(&:text)
  end

  def test_reads_a_table_header_and_body
    source = <<~HTML
      <table>
        <thead><tr><th>No.</th></tr></thead>
        <tbody><tr><td>123</td></tr></tbody>
      </table>
    HTML
    table = parser.parse(source).first

    assert_equal ["No."], table.header
    assert_equal [["123"]], table.rows
  end

  def test_rejects_malformed_or_unsupported_markup
    ["<p><br></p>", "<p><%= code %></p>", "<!DOCTYPE html><p>A</p>", "<p style='color:red'>A</p>"].each do |input|
      assert_raises(Kumihan::Error) { parser.parse(input) }
    end
  end

  private

  def parser
    Kumihan::Html::Parser.new
  end
end
