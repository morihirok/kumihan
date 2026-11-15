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

    assert_equal ["No."], table.header.map(&:text)
    assert_equal ["123"], table.rows.first.map(&:text)
  end

  def test_rejects_malformed_or_unsupported_markup
    ["<p><br></p>", "<p><%= code %></p>", "<!DOCTYPE html><p>A</p>", "<p style='color:red'>A</p>"].each do |input|
      assert_raises(Kumihan::Error) { parser.parse(input) }
    end
  end

  def test_parses_supported_inline_styles
    block = parser.parse('<h2 style="font-size: 18pt; line-height: 25.5pt; TEXT-ALIGN: RIGHT;">Text</h2>').first

    assert_equal({ size: 18.0, line_height: 25.5, align: "right" }, block.style)
  end

  def test_rejects_unsupported_css_and_invalid_values
    ["color: red", "font-size: 12px", "line-height: 0pt", "text-align: justify"].each do |style|
      assert_raises(Kumihan::Error) { parser.parse(%(<p style="#{style}">Text</p>)) }
    end
  end

  def test_combines_column_widths_from_header_and_body
    table = parser.parse(<<~HTML).first
      <table>
        <thead><tr><th style="width: 32pt">A</th><th>B</th></tr></thead>
        <tr><td>A</td><td style="width: 58pt">B</td></tr>
      </table>
    HTML

    assert_equal [32, 58], table.column_widths
  end

  def test_rejects_conflicting_column_widths
    source = <<~HTML
      <table>
        <tr><td style="width: 32pt">A</td></tr>
        <tr><td style="width: 40pt">B</td></tr>
      </table>
    HTML

    assert_raises(Kumihan::Error) { parser.parse(source) }
  end

  private

  def parser
    Kumihan::Html::Parser.new
  end
end
