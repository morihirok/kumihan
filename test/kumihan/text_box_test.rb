# frozen_string_literal: true

require "test_helper"

class KumihanTextBoxTest < Minitest::Test
  def test_inline_end_padding_only_offsets_the_last_line
    metrics = Object.new
    def metrics.string_width(text, font_size:)
      text.size * font_size
    end
    box = Kumihan::Layout::TextBox.new(metrics:, width: 8, font_size: 1, align: :right, inline_end: 3)
    lines = box.layout("ABC 123").lines
    assert_equal %w[ABC 123], lines.map(&:text)
    assert_equal [5, 2], lines.map(&:x_offset)
  end

  def test_keeps_numeric_separators_and_slashes_inside_words_but_breaks_after_hyphens
    metrics = Object.new
    def metrics.string_width(text, font_size:)
      text.size * font_size
    end
    box = Kumihan::Layout::TextBox.new(metrics:, width: 7, font_size: 1)

    assert_equal ["A-", "123,456"], box.layout("A-123,456").lines.map(&:text)
    assert_equal ["ABC-", "123/XYZ"], box.layout("ABC-123/XYZ").lines.map(&:text)
  end

  def test_measures_unbreakable_text_with_the_font_used_by_each_span
    box, expected_width = mixed_font_box
    lines = box.layout(mixed_font_text).lines

    assert_equal %w[A 11], lines.map(&:text)
    assert_in_delta expected_width, lines.last.width
    assert_equal :bold, lines.last.segments.first.face
  end

  def mixed_font_box
    regular = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    bold = Kumihan::Font::Metrics.load(fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf"))
    width = bold.string_width("11", font_size: 10)
    [Kumihan::Layout::TextBox.new(metrics: { regular:, bold: }, width: width + 1, font_size: 10), width]
  end

  def mixed_font_text
    span = Kumihan::Layout::InlineSpan.new("1", :bold, 1.0)
    unit = Kumihan::Layout::InlineUnit.new([span, span])
    Kumihan::Layout::InlineText.new([["A", unit]])
  end

  private :mixed_font_box, :mixed_font_text

  def test_keeps_latin_words_together_after_punctuation
    lines = text_box(width: 14).layout("A\u3002AB").lines

    assert_equal ["A\u3002", "AB"], lines.map(&:text)
  end

  def test_break_all_fills_remaining_space_before_a_word
    lines = text_box(width: 14, word_break: "break-all").layout("A\u3002AB").lines
    assert_equal ["A\u3002A", "B"], lines.map(&:text)
  end

  def test_wraps_by_measured_width_and_reports_height
    result = text_box(width: 11).layout("ABC")

    assert_equal %w[AB C], result.lines.map(&:text)
    assert_equal [11.0, 7.0], result.lines.map(&:width)
    assert_equal 12.0, result.line_height
    assert_equal 24.0, result.height
  end

  def test_preserves_explicit_blank_lines_and_accepts_a_glyph_wider_than_the_box
    result = text_box(width: 5).layout("C\r\n\nA\n")

    assert_equal ["C", "", "A", ""], result.lines.map(&:text)
    assert_equal 48.0, result.height
    assert_equal 0, text_box(width: 5).layout("").height
  end

  def test_rejects_nonpositive_width
    assert_raises(Kumihan::Error) { text_box(width: 0) }
  end

  def test_moves_a_character_with_its_following_punctuation
    result = text_box(width: 11).layout("AB\u3002C")

    assert_equal ["A", "B\u3002", "C"], result.lines.map(&:text)
  end

  def test_keeps_brackets_with_their_content_even_when_wider_than_the_box
    result = text_box(width: 8).layout("A\u300cB\u300dC")

    assert_equal ["A", "\u300cB\u300d", "C"], result.lines.map(&:text)
    assert_equal 12.0, result.lines[1].width
  end

  def test_explicit_newlines_take_precedence_over_kinsoku
    result = text_box(width: 20).layout("A\u300c\n\u3002B")

    assert_equal ["A\u300c", "\u3002B"], result.lines.map(&:text)
  end

  def test_alignment_places_each_line_within_the_box
    assert_equal [0, 0], text_box(width: 11).layout("ABC").lines.map(&:x_offset)
    assert_equal [0, 2], text_box(width: 11, align: :center).layout("ABC").lines.map(&:x_offset)
    assert_equal [0, 4], text_box(width: 11, align: :right).layout("ABC").lines.map(&:x_offset)
  end

  def test_keeps_overflowing_text_at_the_left_edge
    assert_equal [0], text_box(width: 5, align: :right).layout("C").lines.map(&:x_offset)
  end

  def test_custom_line_height_counts_blank_lines
    result = text_box(width: 11, line_height: 20).layout("A\n\nB")

    assert_equal 20, result.line_height
    assert_equal 60, result.height
  end

  def test_rejects_invalid_text_box_styles
    assert_raises(Kumihan::Error) { text_box(width: 10, line_height: 0) }
    assert_raises(Kumihan::Error) { text_box(width: 10, align: :justify) }
  end

  private

  def text_box(width:, **style)
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    Kumihan::Layout::TextBox.new(metrics:, width:, font_size: 10, **style)
  end
end
