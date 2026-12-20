# frozen_string_literal: true

require "test_helper"

class KumihanPageRuleTest < Minitest::Test
  def test_print_line_pitch_rounds_only_implicit_leading_to_css_pixels
    css = "@page { margin: 30pt } p { margin: 0; font-size: 10pt }"
    body = "<p>1<br>2</p>"
    assert_includes render(body, css).first, "10 Tf 30 789.89 Td"
    assert_includes render(body, "#{css} p { line-height: 12.2pt }").first, "10 Tf 30 789.69 Td"
    assert_includes render(body, "#{css} p { font-size: 11pt }").first, "11 Tf 30 787.39 Td"
  end

  def test_print_body_inset_and_first_default_margin
    css = "@page { margin: 30pt }"
    body = '<body><div style="width:100%;page-break-inside:auto"><p>1</p></div></body>'
    assert_includes render(body, css).first, "12 Tf 36 793.89 Td"
    assert_includes render("<!DOCTYPE html>#{body}", css).first, "12 Tf 36 787.89 Td"
    assert_includes render(body, "#{css} p { margin-top: 30pt }").first, "12 Tf 36 769.89 Td"
    assert_includes render(body, "#{css} body { margin: 0 }").first, "12 Tf 30 799.89 Td"
  end

  FOOTER_CSS = <<~CSS
    @page {
      margin: 18pt 24pt; margin-top: 30pt; font-size: 75%;
      @bottom-left { content: counter(page) }
      @bottom-center { content: "3" }
      @bottom-right { content: counter(pages) }
    }
    p { margin:0 }
  CSS

  def test_footer_uses_final_page_count_and_page_specific_numbers
    pages = render('<p>1</p><p style="page-break-before: always">2</p>', FOOTER_CSS)
    assert_equal 2, pages.size
    assert_match(/9 Tf 24 [\d.]+ Td <0001>/, pages.first)
    assert_match(/9 Tf 24 [\d.]+ Td <0002>/, pages.last)
    pages.each do |page|
      assert_includes page, "12 Tf 24 799.89 Td"
      assert_match(/9 Tf 56\d[.\d]* [\d.]+ Td <0002>/, page)
    end
  end

  def test_rejects_overlapping_footer_and_insufficient_margins
    css = '@page { margin: 20pt; @bottom-left { content:"11111111111111111111" } @bottom-center { content:"1" } }'
    assert_raises(Kumihan::Error) { render("<p>1</p>", css, page_width: 130) }
    css = '@page { margin: 2pt; @bottom-left { content: "3" } }'
    assert_raises(Kumihan::Error) { render("<p>1</p>", css) }
  end

  def test_empty_page_still_has_a_footer
    assert_match(/9 Tf 24 [\d.]+ Td <0001>/, render("<p></p>", FOOTER_CSS).first)
  end

  private

  def render(html, css, **)
    font_path = fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
    pdf_page_contents(Kumihan.render(html, font_path:, css:, **))
  end
end
