# frozen_string_literal: true

require "test_helper"

class KumihanHtmlStyleResolverTest < Minitest::Test
  def setup
    sheet = Kumihan::Css::Stylesheet.new(["div { font-size: 14pt } p { font-size: 150%; text-align: right }"])
    @resolver = Kumihan::Html::StyleResolver.new(sheet, base_size: 12)
    @paragraph = REXML::Document.new("<div><p>1</p></div>").root.elements.first
  end

  def test_reuses_computed_style
    style = @resolver.resolve(@paragraph)
    assert_equal 21, style[:size]
    assert_predicate style, :frozen?
    assert_same style, @resolver.resolve(@paragraph)
  end

  def test_presentation_attributes_do_not_override_css_or_leak_into_inherited_styles
    override = @resolver.resolve(@paragraph, presentation: { width: 60, align: "left" })
    assert_equal 60, override[:width]
    assert_equal "right", override[:align]
    refute @resolver.resolve(@paragraph).key?(:width)
  end
end
