# frozen_string_literal: true

require "test_helper"

class KumihanCssPolicyTest < Minitest::Test
  def test_strict_by_default_and_after_a_relaxed_render
    html = '<p style="overflow: hidden">1</p>'
    assert_pdf_document(Kumihan.render(html, font_path:, unsupported_css: :ignore))
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, unsupported_css: :invalid) }
  end

  def test_ignores_only_unsupported_declarations
    html = <<~HTML
      <style>p { font-size: 18pt; zoom: 1; text-align: right }</style>
      <p style="font-size: 1em; display: table-row-group; color: #333">1</p>
    HTML
    expected = '<p style="font-size: 18pt; text-align: right; color: #333">1</p>'
    warnings = []
    pdf = Kumihan.render(html, font_path:, unsupported_css: :ignore, on_warning: warnings.method(:<<))

    assert_empty warnings
    assert_equal Kumihan.render(expected, font_path:), pdf
  end

  def test_warns_once_for_each_declaration_including_parent_styles
    html = <<~HTML
      <style>p { overflow-y: scroll }</style>
      <div style="zoom: 1"><p>1</p><p><span style="float: right; white-space: nowrap">23</span></p></div>
    HTML
    warnings = []
    Kumihan.render(html, font_path:, unsupported_css: :warn, on_warning: warnings.method(:<<))

    assert_equal 3, warnings.size
    assert_equal(%w[overflow-y zoom float], warnings.map { |warning| warning.message[/overflow-y|zoom|float/] })
  end

  def test_ignore_does_not_hide_invalid_input_or_layout_errors
    ['<p style="color">1</p>', '<p style="font-size: 0pt">1</p>', '<p style="width: 900pt">1</p>',
     "<span>1</span>", '<img src="missing">'].each do |html|
      assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, unsupported_css: :ignore) }
    end
  end

  private

  def font_path
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end
end
