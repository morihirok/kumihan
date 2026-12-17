# frozen_string_literal: true

require "test_helper"

class KumihanEmbeddedFontTest < Minitest::Test
  def test_embeds_the_font_program_and_maps_pdf_codes_to_glyphs
    writer = Kumihan::Writer.new(font_path:)
    writer.text("\u8acb\u6c42\u66f8\u8acb", x: 72, y: 720)
    pdf = writer.render

    assert_pdf_includes_all(pdf, ["/Subtype /Type0", "/Encoding /Identity-H", "/Subtype /CIDFontType2"])
    assert_compressed_font(pdf)
    assert_equal expected_glyph_map, referenced_stream(pdf, "CIDToGIDMap").unpack("n*")
    assert_includes pdf, "<0001000200030001> Tj"
  end

  def assert_compressed_font(pdf)
    assert_includes pdf, "/Length1 #{File.size(font_path)} /Filter /FlateDecode"
    assert_equal File.binread(font_path), Zlib::Inflate.inflate(referenced_stream(pdf, "FontFile2"))
  end

  def test_maps_pdf_codes_back_to_unicode_across_pages
    writer = Kumihan::Writer.new(font_path:)
    writer.text("\u8acb", x: 72, y: 720)
    writer.new_page.text("\u6c42\u8acb", x: 72, y: 720)
    pdf = writer.render

    assert_equal 2, pdf_page_count(pdf)
    assert_equal 1, pdf.scan("/FontFile2 ").size
    assert_includes referenced_stream(pdf, "ToUnicode"), "<0001> <8acb>\n<0002> <6c42>"
    assert_includes pdf, "<00020001> Tj"
  end

  private

  def font_path
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end

  def expected_glyph_map
    [0, *Kumihan::Font::Metrics.load(font_path).glyph_ids_for("\u8acb\u6c42\u66f8")]
  end

  def referenced_stream(pdf, key)
    object_number = pdf.match(%r{/#{key} (\d+) 0 R})[1]
    stream = pdf.match(%r{\n#{object_number} 0 obj\n<< /Length (\d+)[^\n]*\nstream\n})
    pdf.byteslice(stream.end(0), stream[1].to_i)
  end
end
