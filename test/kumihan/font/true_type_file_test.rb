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
    assert_empty font.family_names
  end

  def test_rejects_out_of_bounds_family_name_records
    malformed = [0, 1, 18, 3, 1, 1033, 1, 8, 100].pack("n*")
    with_generated_true_type_file_for_edge_case("name" => malformed) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)
      assert_raises(Kumihan::Error) { font.family_names }
    end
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

  def test_reads_short_loca_as_byte_offsets
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/zen-kaku-gothic-new-subset.ttf"))

    assert_equal 12, font.number_of_glyphs
    assert_equal 13, font.glyph_offsets.size
    assert_predicate font.glyph_offsets, :frozen?
    assert_equal [550, 772], font.glyph_offsets.slice(5, 2)
  end

  def test_reads_japanese_and_empty_glyph_records
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/zen-kaku-gothic-new-subset.ttf"))

    assert_equal font.table_data("glyf").byteslice(550...772), font.glyph_data(font.glyph_id_for("\u8acb"))
    assert_empty font.glyph_data(11)
  end

  def test_rejects_invalid_glyph_ids
    font = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/zen-kaku-gothic-new-subset.ttf"))

    [-1, font.number_of_glyphs, 1.5].each do |id|
      assert_raises(Kumihan::Error) { font.glyph_data(id) }
    end
  end

  def test_long_loca_supports_offsets_beyond_unsigned_short
    with_glyph_records([0, 65_536, 65_540], data: "last".rjust(65_540, "\0")) do |font|
      assert_equal "last", font.glyph_data(1)
    end
  end

  def test_rejects_truncated_decreasing_or_out_of_bounds_offsets
    [[0, 2], [0, 4, 2], [0, 2, 5]].each do |offsets|
      with_glyph_records(offsets) do |font|
        assert_raises(Kumihan::Error) { font.glyph_offsets }
      end
    end
  end

  def test_rejects_unknown_loca_format
    with_glyph_records([0, 2, 4], format: 2) do |font|
      assert_raises(Kumihan::Error) { font.glyph_offsets }
    end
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

  def test_maps_format_12_groups_and_gaps
    with_format12([65, 67, 1], [0x20000, 0x20001, 10]) do |font|
      assert_equal([0, 1, 3, 0, 10, 11], [64, 65, 67, 68, 0x20000, 0x20001].map { |c| font.glyph_id_for(c) })
    end
  end

  def test_rejects_broken_format_12_groups
    [[[2, 1, 1]], [[1, 5, 1], [5, 7, 2]], [[1, 2, 65_535]], [[1, 2]]].each do |groups|
      with_format12(*groups) { |font| assert_raises(Kumihan::Error) { font.glyph_id_for(1) } }
    end
  end

  private

  def with_format12(*groups)
    records = groups.flatten.pack("N*")
    cmap = [0, 1, 3, 10, 12, 12, 0, 16 + records.bytesize, 0, groups.size].pack("n4Nn2N3")
    with_generated_true_type_file_for_edge_case("cmap" => cmap + records) do |path|
      yield Kumihan::Font::TrueTypeFile.new(path)
    end
  end

  def with_glyph_records(offsets, format: 1, data: "abcd")
    head = MinimalTrueType.head_table(units_per_em: 1000)
    head[50, 2] = [format].pack("s>")
    with_generated_true_type_file_for_edge_case(
      "head" => head, "maxp" => [0x00010000, 2].pack("Nn"), "loca" => offsets.pack("N*"), "glyf" => data
    ) { |path| yield Kumihan::Font::TrueTypeFile.new(path) }
  end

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
