# frozen_string_literal: true

require "tempfile"
require "test_helper"

class KumihanFontTrueTypeFileTest < Minitest::Test
  # Prefer test/fixtures/fonts/minimal.ttf for normal TrueTypeFile coverage.
  # Generate temporary fonts only for edge cases that the shared fixture should not encode.
  def test_reads_table_directory
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 0x00010000, font.scaler_type
    assert font.table?("head")
    assert font.table?("cmap")
    refute font.table?("name")
  end

  def test_reads_table_data
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 0, font.table_data("cmap").byteslice(0, 2).unpack1("n")
  end

  def test_reads_units_per_em_from_head_table
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 1000, font.units_per_em
  end

  def test_reads_number_of_h_metrics
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 4, font.number_of_h_metrics
  end

  def test_reads_glyph_width_from_hmtx_table
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 300, font.glyph_width(0)
    assert_equal 500, font.glyph_width(1)
    assert_equal 600, font.glyph_width(2)
    assert_equal 700, font.glyph_width(3)
  end

  def test_reads_glyph_id_from_cmap_table
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 1, font.glyph_id_for("A")
    assert_equal 2, font.glyph_id_for("B")
    assert_equal 3, font.glyph_id_for("C")
    assert_equal 0, font.glyph_id_for("Z")
  end

  def test_reads_glyph_id_from_cmap_glyph_id_array
    with_glyph_id_array_cmap_font do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 9, font.glyph_id_for("A")
      assert_equal 0, font.glyph_id_for("B")
      assert_equal 11, font.glyph_id_for("C")
      assert_equal 0, font.glyph_id_for("Z")
    end
  end

  def test_reads_glyph_width_for_character
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))

    assert_equal 500, font.glyph_width_for("A")
    assert_equal 600, font.glyph_width_for("B")
    assert_equal 700, font.glyph_width_for("C")
  end

  def test_uses_last_long_metric_for_glyphs_after_h_metric_count
    with_generated_true_type_file_for_edge_case(
      "hhea" => MinimalTrueType.hhea_table(number_of_h_metrics: 2),
      "hmtx" => MinimalTrueType.hmtx_table([500, 600], left_side_bearings: [10, 20, 30])
    ) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 600, font.glyph_width(2)
      assert_equal 600, font.glyph_width(4)
    end
  end

  def test_reports_cmap_table_outside_font_bounds
    data = MinimalTrueType.build("cmap" => MinimalTrueType.cmap_format4_table({ 65 => 1 }))
    data[20, 4] = [data.bytesize + 50].pack("N")
    Tempfile.create(["broken-cmap", ".ttf"]) do |file|
      File.binwrite(file.path, data)
      font = Kumihan::Font::TrueTypeFile.new(file.path)
      error = assert_raises(Kumihan::Error) { font.glyph_id_for("A") }

      assert_includes error.message, "TrueType table cmap read outside bounds"
    end
  end

  def test_reports_truncated_cmap_record
    with_generated_true_type_file_for_edge_case("cmap" => [0, 1, 3, 1].pack("n*")) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)
      error = assert_raises(Kumihan::Error) { font.glyph_id_for("A") }

      assert_includes error.message, "read outside bounds"
    end
  end

  private

  def with_generated_true_type_file_for_edge_case(tables)
    Tempfile.create(["kumihan-font", ".ttf"]) do |file|
      file.binmode
      file.write(MinimalTrueType.build(tables))
      file.flush

      yield file.path
    end
  end

  def with_glyph_id_array_cmap_font(&)
    with_generated_true_type_file_for_edge_case(
      "cmap" => MinimalTrueType.cmap_format4_table_with_glyph_id_array(
        start_code: 65,
        glyph_ids: [7, 0, 9],
        id_delta: 2
      ),
      &
    )
  end
end
