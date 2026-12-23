# frozen_string_literal: true

require "test_helper"

class KumihanTablePaginatorTest < Minitest::Test
  Row = Data.define(:height)

  def test_closing_padding_is_reserved_only_with_the_last_row
    row = Row.new(20)
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 40, continuation_height: 40, end_inset: 5)
    assert_equal [[row, row], [row], [row]], paginator.paginate([row] * 4)
  end

  def test_footer_is_reserved_only_on_pages_with_body_content
    header, row, footer = [10, 30, 15].map { |height| Row.new(height) }
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 50, continuation_height: 55)

    assert_equal [[], [header, row, footer], [row, footer]],
                 paginator.paginate([row, row], header:, footer:, repeat_header: false)
  end

  def test_keeps_nonrepeating_header_with_first_row_and_uses_full_continuation_height
    header, first, second = [15, 30, 45].map { |height| Row.new(height) }
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 30, continuation_height: 45)

    assert_equal [[], [header, first], [second]], paginator.paginate([first, second], header:, repeat_header: false)
  end

  def test_keeps_exact_fit_and_packs_complete_rows_on_the_next_page
    first, second, third = [30, 40, 20].map { |height| Row.new(height) }
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 30, continuation_height: 60)

    assert_equal [[first], [second, third]], paginator.paginate([first, second, third])
  end

  def test_preserves_current_page_when_first_row_needs_a_fresh_page
    row = Row.new(40)
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 30, continuation_height: 60)

    assert_equal [[], [row]], paginator.paginate([row])
  end

  def test_rejects_a_row_taller_than_available_on_a_fresh_page
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 30, continuation_height: 60)

    assert_raises(Kumihan::Error) { paginator.paginate([Row.new(61)]) }
  end

  def test_reserves_header_space_on_each_page
    header, first, second = [15, 20, 30].map { |height| Row.new(height) }
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 35, continuation_height: 45)

    assert_equal [[header, first], [header, second]], paginator.paginate([first, second], header:)
  end

  def test_does_not_leave_a_header_by_itself_when_a_body_row_exists
    header, row = [15, 30].map { |height| Row.new(height) }
    paginator = Kumihan::Layout::TablePaginator.new(first_height: 20, continuation_height: 45)

    assert_equal [[], [header, row]], paginator.paginate([row], header:)
    assert_raises(Kumihan::Error) { paginator.paginate([Row.new(31)], header:) }
  end
end
