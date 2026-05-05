# frozen_string_literal: true

require "tempfile"
require "test_helper"

class KumihanFontTrueTypeFileTest < Minitest::Test
  def test_reads_table_directory
    with_true_type_file("head" => head_table(units_per_em: 1000), "cmap" => "cmap-data") do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 0x00010000, font.scaler_type
      assert font.table?("head")
      assert font.table?("cmap")
      refute font.table?("name")
    end
  end

  def test_reads_table_data
    with_true_type_file("head" => head_table(units_per_em: 1000), "cmap" => "cmap-data") do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal "cmap-data", font.table_data("cmap")
    end
  end

  def test_reads_units_per_em_from_head_table
    with_true_type_file("head" => head_table(units_per_em: 2048)) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 2048, font.units_per_em
    end
  end

  def test_reads_number_of_h_metrics
    with_true_type_file("hhea" => hhea_table(number_of_h_metrics: 3)) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 3, font.number_of_h_metrics
    end
  end

  def test_reads_glyph_width_from_hmtx_table
    with_true_type_file(
      "hhea" => hhea_table(number_of_h_metrics: 3),
      "hmtx" => hmtx_table([500, 600, 700])
    ) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 500, font.glyph_width(0)
      assert_equal 600, font.glyph_width(1)
      assert_equal 700, font.glyph_width(2)
    end
  end

  def test_uses_last_long_metric_for_glyphs_after_h_metric_count
    with_true_type_file(
      "hhea" => hhea_table(number_of_h_metrics: 2),
      "hmtx" => hmtx_table([500, 600], left_side_bearings: [10, 20, 30])
    ) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 600, font.glyph_width(2)
      assert_equal 600, font.glyph_width(4)
    end
  end

  private

  def with_true_type_file(tables)
    Tempfile.create(["kumihan-font", ".ttf"]) do |file|
      file.binmode
      file.write(true_type_data(tables))
      file.flush

      yield file.path
    end
  end

  def true_type_data(tables)
    offset = 12 + (tables.length * 16)
    records = +""
    bodies = +""

    tables.each do |tag, body|
      records << table_record(tag, offset, body.bytesize)
      bodies << body
      offset += body.bytesize
    end

    offset_table(tables.length) + records + bodies
  end

  def offset_table(table_count)
    [0x00010000, table_count, 0, 0, 0].pack("Nnnnn")
  end

  def table_record(tag, offset, length)
    tag + [0, offset, length].pack("NNN")
  end

  def head_table(units_per_em:)
    ("\0" * 18) + [units_per_em].pack("n") + ("\0" * 34)
  end

  def hhea_table(number_of_h_metrics:)
    ("\0" * 34) + [number_of_h_metrics].pack("n")
  end

  def hmtx_table(widths, left_side_bearings: [])
    widths.map { |width| [width, 0].pack("nn") }.join + left_side_bearings.pack("n*")
  end
end
