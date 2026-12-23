# frozen_string_literal: true

require "test_helper"

class KumihanCssPolicyTest < Minitest::Test
  def test_browser_recognizes_the_supplied_font_family_without_system_lookup
    options = { font_path:, html_defaults: :browser }
    html = "<p>1</p>"
    css = 'p {font-family:"zen kaku gothic new"}'
    assert_equal Kumihan.render(html, **options), Kumihan.render(html, css:, **options)
    assert_raises(Kumihan::Error) { Kumihan.render(html, css: "p {font-family:Unavailable}", **options) }
  end

  def test_browser_font_face_alias_uses_only_the_supplied_font
    html = "<p>1</p>"
    options = { font_path:, html_defaults: :browser }
    css = <<~CSS
      p {font-family: Print}
      @font-face {font-family: "Print"; src: url(data:font/ttf;base64,AA==) format("truetype")}
      @font-face {font-family: Print; font-weight:700; src: local("Bold")}
    CSS
    assert_equal Kumihan.render(html, **options), Kumihan.render(html, css:, **options)
    assert_raises(Kumihan::Error) { Kumihan.render(html, css: "p {font-family:Print}", **options) }
    assert_raises(Kumihan::Error) { Kumihan.render(html, css: "@font-face {font-family:Print}", **options) }
  end

  def test_generic_family_fallback_uses_the_supplied_font_for_page_and_body
    html = "<body><p>1</p></body>"
    css = '@page { margin:24pt; @bottom-left { content:"2" } }'
    family = 'font-family: "Local Face", Example, sans-serif;'
    styled = css.sub("margin:", "#{family} margin:") + " body { #{family} }"
    assert_equal Kumihan.render(html, css:, font_path:), Kumihan.render(html, css: styled, font_path:)
  end

  def test_family_requires_a_valid_generic_fallback
    ["Example", "'sans-serif'", "url(example), sans-serif", "Example,,serif"].each do |family|
      assert_raises(Kumihan::Error) { Kumihan.render("<p>1</p>", font_path:, css: "p { font-family: #{family} }") }
    end
  end

  def test_negative_margin_is_unsupported_but_negative_padding_is_invalid
    html = '<p style="margin-top:-1mm">1</p>'
    warnings = []
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    Kumihan.render(html, font_path:, unsupported_css: :warn, on_warning: warnings.method(:<<))
    assert_match(/margin-top/, warnings.fetch(0).message)
    assert_raises(Kumihan::Error) do
      Kumihan.render(html.sub("margin", "padding"), font_path:, unsupported_css: :ignore)
    end
  end

  def test_unsupported_page_boxes_are_reported_without_eating_following_styles
    css = '@page { @bottom-left { content: "Page" } } p { font-size: 16pt }'
    warnings = []
    html = "<p>1</p>"
    assert_raises(Kumihan::Error) { Kumihan.render(html, css:, font_path:) }
    result = Kumihan.render(html, css:, font_path:, unsupported_css: :warn, on_warning: warnings.method(:<<))

    assert_equal Kumihan.render(html, css: "p { font-size:16pt }", font_path:), result
    assert_match(/@page/, warnings.fetch(0).message)
  end

  def test_zero_line_height_requires_an_explicit_relaxed_policy
    html = '<p style="line-height:0; font-size:14pt">1</p>'
    warnings = []
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    pdf = Kumihan.render(html, font_path:, unsupported_css: :warn, on_warning: warnings.method(:<<))

    assert_equal Kumihan.render('<p style="font-size:14pt">1</p>', font_path:), pdf
    assert_match(/line-height/, warnings.fetch(0).message)
  end

  def test_skips_screen_only_rules_without_losing_later_styles
    html = <<~HTML
      <style>@media only screen and (max-width: 500px) {
          p::after { content: "}" }
          @media screen { p { display: grid } }
        }
        p { font-size: 16pt }
      </style>
      <p>1</p>
    HTML
    assert_equal Kumihan.render('<p style="font-size:16pt">1</p>', font_path:), Kumihan.render(html, font_path:)
  end

  def test_does_not_discard_mixed_media_or_unclosed_blocks
    ["@media screen, print { p { color: #ccc } }", "@media screen { p { color: #ccc }"].each do |css|
      assert_raises(Kumihan::Error) { Kumihan.render("<p>1</p>", css:, font_path:) }
    end
  end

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
