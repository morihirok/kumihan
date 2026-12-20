# frozen_string_literal: true

require "test_helper"

class KumihanFontMetricsTest < Minitest::Test
  def test_line_height_rounds_each_extent_and_falls_back_for_missing_extents
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/zen-kaku-gothic-new-subset.ttf"))
    assert_equal 18, metrics.line_height(font_size: 12, pixel: 0.75)
    minimal = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))
    assert_in_delta 14.4, minimal.line_height(font_size: 12, pixel: 0.75)
  end

  def test_loads_true_type_file
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_instance_of Kumihan::Font::TrueTypeFile, metrics.font_file
    assert_equal 1000, metrics.units_per_em
  end

  def test_delegates_glyph_id_lookup
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_equal 1, metrics.glyph_id_for("A")
    assert_equal 0, metrics.glyph_id_for("Z")
  end

  def test_calculates_glyph_ids_for_string
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_equal [1, 2, 3, 0], metrics.glyph_ids_for("ABCZ")
  end

  def test_reads_glyph_width_in_font_units
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_equal 500, metrics.glyph_width("A")
    assert_equal 700, metrics.glyph_width("C")
  end

  def test_calculates_glyph_widths_for_string
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_equal [500, 600, 700, 300], metrics.glyph_widths_for("ABCZ")
  end

  def test_scales_glyph_width_to_points
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_in_delta 5.0, metrics.glyph_width_in_points("A", font_size: 10)
    assert_in_delta 8.4, metrics.glyph_width_in_points("C", font_size: 12)
  end

  def test_calculates_string_width_in_points
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts/minimal.ttf"))

    assert_in_delta 18.0, metrics.string_width("ABC", font_size: 10)
  end
end
