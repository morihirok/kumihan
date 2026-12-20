# frozen_string_literal: true

require "test_helper"

class KumihanParagraphPaginatorTest < Minitest::Test
  def test_keeps_two_lines_on_the_last_page_if_both_pages_can_hold_two
    layout = measure("A\nB\nC\nA")
    pages = Kumihan::Layout::ParagraphPaginator.new.paginate(layout, first_height: 46, page_height: 46)

    assert_equal [34, 34], pages.map(&:height)
    assert_equal(layout.blocks.first.text_layout.lines, pages.flat_map { |page| page.blocks.first.text_layout.lines })
  end

  def test_preserves_measured_lines
    layout = measure("A\n\nB\nC\nA")
    pages = Kumihan::Layout::ParagraphPaginator.new.paginate(layout, first_height: 22, page_height: 45)
    blocks = pages.flat_map(&:blocks)

    lines = blocks.flat_map { |block| block.text_layout.lines }
    assert_equal layout.blocks.first.text_layout.lines, lines
  end

  def test_sizes_each_fragment_box
    layout = measure("A\n\nB\nC\nA")
    pages = Kumihan::Layout::ParagraphPaginator.new.paginate(layout, first_height: 22, page_height: 45)
    borders = pages.flat_map(&:blocks).map(&:border_box)

    assert_equal [22, 34, 34], pages.map(&:height)
    assert_equal [17, 29, 29], borders.map(&:height)
  end

  def test_rejects_a_line_and_box_too_tall_for_a_fresh_page
    paginator = Kumihan::Layout::ParagraphPaginator.new

    assert_raises(Kumihan::Error) { paginator.paginate(measure("A"), first_height: 10, page_height: 21) }
  end

  def test_reserves_the_font_size_when_fitting_short_line_heights
    layout = measure("A\nB\nC\nA", line_height: 4)
    pages = Kumihan::Layout::ParagraphPaginator.new.paginate(layout, first_height: 20, page_height: 24)

    assert_equal [20, 24, 20], pages.map(&:height)
  end

  private

  def measure(text, line_height: nil)
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    box = Kumihan::Layout::TextBox.new(metrics:, width: 40, font_size: 10, line_height:)
    Kumihan::Layout::BlockLayout.new(box, margin: 2, padding: 2, border: 1).layout([text])
  end
end
