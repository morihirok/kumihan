# frozen_string_literal: true

require "test_helper"

class KumihanParagraphPaginatorTest < Minitest::Test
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

  private

  def measure(text)
    metrics = Kumihan::Font::Metrics.load(fixture_path("fonts", "minimal.ttf"))
    box = Kumihan::Layout::TextBox.new(metrics:, width: 40, font_size: 10)
    Kumihan::Layout::BlockLayout.new(box, margin: 2, padding: 2, border: 1).layout([text])
  end
end
