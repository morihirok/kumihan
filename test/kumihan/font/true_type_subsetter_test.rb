# frozen_string_literal: true

require "test_helper"
require "tempfile"

class KumihanTrueTypeSubsetterTest < Minitest::Test
  def setup
    @font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/zen-kaku-gothic-new-subset.ttf"))
    @subsetter = Kumihan::Font::TrueTypeSubsetter.new(@font)
  end

  def test_preserves_used_glyphs_ids_and_metrics
    used = @font.glyph_id_for("\u8acb")
    with_subset([used]) do |font|
      assert_equal @font.number_of_glyphs, font.number_of_glyphs
      assert_equal used, font.glyph_id_for("\u8acb")
      assert_equal @font.glyph_width(used), font.glyph_width(used)
      assert_equal @font.glyph_data(used), font.glyph_data(used)
    end
  end

  def test_omits_unused_outlines
    unused = @font.glyph_id_for("\u6c42")
    with_subset([1]) do |font|
      refute_empty @font.glyph_data(unused)
      assert_empty font.glyph_data(unused)
    end
  end

  def test_checksums_and_alignment
    with_subset([1, 5]) do |font|
      assert_equal 0xb1b0afba, checksum(font.data)
      font.tables.each_value { |table| assert_table(font, table) }
    end
  end

  def test_unused_font_has_empty_glyphs
    with_subset([]) do |font|
      assert_equal [0], font.glyph_offsets.uniq
      assert_empty font.glyph_data(0)
    end
  end

  private

  def assert_table(font, table)
    assert_equal 0, table.offset % 4
    data = font.table_data(table.tag)
    data[8, 4] = [0].pack("N") if table.tag == "head"
    assert_equal table.checksum, checksum(data), table.tag
  end

  def checksum(data)
    "#{data}\u0000\u0000\u0000".unpack("N*").sum & 0xffffffff
  end

  def with_subset(ids)
    Tempfile.create(["subset", ".ttf"]) do |file|
      File.binwrite(file.path, @subsetter.build(ids))
      yield Kumihan::Font::TrueTypeFile.new(file.path)
    end
  end
end
