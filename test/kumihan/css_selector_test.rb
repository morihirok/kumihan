# frozen_string_literal: true

require "test_helper"

class KumihanCssSelectorTest < Minitest::Test
  def test_percent_line_height_is_computed_before_inheritance
    html = "<div><p>A</p><p>B</p></div>"
    css = "div {font-size:10pt; line-height:150%} p {font-size:8pt} p:last-child {line-height:normal}"
    first, second = parse(html, css:, html_defaults: :browser).first.children
    assert_equal 15, first.style[:line_height]
    refute second.style[:line_height]
  end

  def test_relative_letter_spacing_uses_the_element_font_size
    html = "<div><p>A</p></div>"
    css = "div {font-size:20pt; letter-spacing:-.02em} p {font-size:10pt}"
    assert_in_delta(-0.4, parse(html, css:).first.style[:letter_spacing])
  end

  def test_browser_text_and_page_break_aliases
    html = "<p>A</p>"
    css = "p {text-wrap:normal; word-wrap:break-word; break-inside:avoid}"
    style = parse(html, css:, html_defaults: :browser).first.children.first.style
    assert_equal "break-word", style[:overflow_wrap]
    assert style[:avoid_break]
  end

  def test_standalone_inline_heading_does_not_add_default_block_margins
    html = '<div><h1 style="display:inline">A</h1></div>'
    style = parse(html, html_defaults: :browser).first.children.first.style
    assert_equal 24, style[:size]
    refute style.key?(:margin_bottom)
  end

  def test_negated_child_positions_filter_rows_and_columns
    css = "tr:not(:last-child) td:not(:nth-child(2)) {padding:4pt} td {padding:1pt}"
    row = "<tr><td>A</td><td>B</td></tr>"
    table = parse("<table>#{row}#{row}</table>", css:).first
    assert_equal [4, 1, 1, 1], table.rows.flatten.map(&:padding)
  end

  def test_browser_accepts_explicitly_disabled_shadow_only
    html = "<p>A</p>"
    assert parse(html, css: "p {box-shadow:none}", html_defaults: :browser)
    assert_raises(Kumihan::Error) { parse(html, css: "p {box-shadow:1px 1px black}", html_defaults: :browser) }
  end

  def test_root_variables_are_case_sensitive_and_resolved_after_all_stylesheets
    css = "p {font-size:var(--Size)} :root {--Size:10pt; --size:15pt}"
    html = '<style>:root {--Size:13pt}</style><p style="line-height:var(--size)">A</p>'
    assert_equal [13, 15], parse(html, css:).first.style.values_at(:size, :line_height)
    assert_raises(Kumihan::Error) { parse("<p>A</p>", css: "p {font-size:var(--Size)}") }
  end

  def test_root_variable_priority_and_literal_fallback
    css = ":root {--w:3pt !important; --w:1pt} p {border:var(--w) solid; padding:var(--gap, 3pt)}"
    assert_equal [3, 3], parse("<p>A</p>", css:).first.style.values_at(:border, :padding)
  end

  def test_explicit_line_height_inheritance_overrides_an_earlier_rule
    css = "div {line-height:19pt} p {line-height:12pt} .copy {line-height:inherit}"
    blocks = parse('<div><p>A</p><p class="copy">B</p></div>', css:)
    assert_equal([12, 19], blocks.map { |block| block.style[:line_height] })
  end

  def test_child_positions_count_only_elements_and_preserve_specificity
    css = "td:nth-child(2) {padding:4pt} tr > td:last-child {padding:6pt} td {padding:1pt}"
    html = "<table><tr><td>A</td> <!-- note --> <td>B</td><td>C</td></tr></table>"
    assert_equal [1, 4, 6], parse(html, css:).first.rows.first.map(&:padding)
    assert_raises(Kumihan::Error) { parse(html, css: "td:nth-child(odd) {padding:2pt}") }
  end

  def test_browser_screen_settings_and_body_height_do_not_change_print_flow
    css = "body {-webkit-font-smoothing:antialiased; -webkit-text-size-adjust:none; height:100%}"
    html = "<p>A</p>"
    assert_equal parse(html, html_defaults: :browser), parse(html, css:, html_defaults: :browser)
    assert_raises(Kumihan::Error) { parse(html, css: "p {height:100%}", html_defaults: :browser) }
  end

  def test_browser_only_reports_unsupported_declarations_on_matching_rules
    css = ".unused {display:grid} p {font-size:14pt}"
    html = "<p>A</p>"
    assert_raises(Kumihan::Error) { parse(html, css:) }
    assert parse(html, css:, html_defaults: :browser)
    assert_raises(Kumihan::Error) { parse('<p class="unused">A</p>', css:, html_defaults: :browser) }
    assert_raises(Kumihan::Error) { parse(html, css: ".unused {bad}", html_defaults: :browser) }
  end

  def test_browser_reports_shared_rule_once
    warnings = []
    css = "p, .item {display:grid}"
    parse('<p class="item">A</p><p>B</p>', css:, html_defaults: :browser,
                                           unsupported_css: :warn, on_warning: warnings.method(:<<))
    assert_equal 1, warnings.size
  end

  def test_first_child_matches_first_element_and_counts_as_a_class
    css = "tbody > tr:first-child td {padding-top:5pt} table tbody tr td {padding-top:1pt}"
    table = parse(<<~HTML, css:).first
      <table><tbody>
        <!-- note -->
        <tr><td>A</td><td>B</td></tr>
        <tr><td>C</td><td>D</td></tr>
      </tbody></table>
    HTML
    padding = table.rows.flatten.map { |cell| cell.padding_edges[:padding_top] }
    assert_equal [5, 5, 1, 1], padding
  end

  def test_external_stylesheet_precedes_embedded_rules_and_respects_specificity
    css = ".notice { text-align: right } p { font-size: 12pt; color: #ccc !important }"
    html = %(<style>p { text-align: left; font-size: 15pt }</style><p class="notice" style="color: #000">A</p>)
    block = parse(html, css:).first

    assert_equal 15, block.style[:size]
    assert_equal "right", block.style[:align]
    assert_equal [0.8, 0.8, 0.8], block.style[:color]
  end

  def test_invalid_external_stylesheet
    [123, "\xff".b.force_encoding("UTF-8"), "p { color: #000"].each do |css|
      assert_raises(Kumihan::Error) { parse("<p>A</p>", css:) }
    end
  end

  def test_descendant_and_child_combinators
    blocks = parse(<<~HTML)
      <style>.report p.item.wide { font-size: 18pt } #main > p { text-align: right }</style>
      <div class="report" id="main">
        <p class="wide item">A</p>
        <div><p class="item wide">B</p></div>
        <p class="item">C</p>
      </div><p class="wide item">D</p>
    HTML

    styles = blocks.map { |block| block.style.slice(:size, :align) }
    assert_equal [{ size: 18, align: "right" }, { size: 18 }, { align: "right" }, {}], styles
  end

  def test_child_constraint_can_match_an_earlier_ancestor
    blocks = parse(<<~HTML)
      <style>.outer>.middle p { font-size: 20pt }</style>
      <div class="outer"><div class="middle"><div class="middle"><p>A</p></div></div></div>
    HTML

    assert_equal 20, blocks.first.style[:size]
  end

  def test_only_matching_list_entries_affect_specificity
    blocks = parse(<<~HTML)
      <style>
        #first, p { font-size: 10pt }
        .item { font-size: 12pt }
        .item, h1 { font-size: 14pt }
      </style>
      <p id="first" class="item">A</p><p class="item">B</p><h1>C</h1>
    HTML

    assert_equal([10, 14, 14], blocks.map { |block| block.style[:size] })
  end

  def test_important_is_per_property_and_respects_inline_priority
    block = parse(<<~HTML).first
      <style>
        #title { font-size: 20pt; text-align: right !important; color: #000 !important }
        p { text-align: left !important }
      </style>
      <p id="title" style="font-size: 10pt; text-align: center; color: #fff !IMPORTANT; color: #000">A</p>
    HTML

    assert_equal 10, block.style[:size]
    assert_equal "right", block.style[:align]
    assert_equal [1, 1, 1], block.style[:color]
  end

  def test_table_ancestors_and_inheritance
    table = parse(<<~HTML).first
      <style>
        .report table > tbody { font-size: 16pt !important }
        tr > td.amount { font-size: 10pt; text-align: right }
      </style>
      <div class="report"><table><tbody><tr><td>A</td><td class="amount">B</td></tr></tbody></table></div>
    HTML

    assert_equal [16, 10], table.rows.first.map(&:font_size)
    assert_equal "right", table.rows.first.last.align
  end

  def test_charset_and_pseudo_selector_policy
    html = <<~HTML
      <style>@charset "UTF-8"; .line::after { content: ""; clear: both }
      p:not(.a, .b), p { font-size: 14pt }</style><p>A</p>
    HTML
    warnings = []
    assert_raises(Kumihan::Error) { parse(html) }
    blocks = parse(html, unsupported_css: :warn, on_warning: warnings.method(:<<))

    assert_equal 14, blocks.first.style[:size]
    assert_equal 2, warnings.size
  end

  def test_rejects_malformed_selectors_even_when_ignoring_declarations
    ["p,", "div >> p", ".a.", "> p"].each do |selector|
      html = "<style>#{selector} { color: #000 }</style><p>A</p>"
      assert_raises(Kumihan::Error) { parse(html, unsupported_css: :ignore) }
    end
  end

  private

  def parse(html, **)
    Kumihan::Html::Parser.new(**).parse(html)
  end
end
