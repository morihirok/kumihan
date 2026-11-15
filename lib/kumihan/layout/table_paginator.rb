# frozen_string_literal: true

module Kumihan
  module Layout
    # Groups complete table rows into pages, preserving their order.
    class TablePaginator
      def initialize(first_height:, continuation_height:)
        @first_height = first_height
        @continuation_height = continuation_height
      end

      def paginate(rows)
        remaining = @first_height
        rows.each_with_object([[]]) do |row, pages|
          if exceeds?(row.height, remaining)
            raise Error, "Table row is too tall for a page" if exceeds?(row.height, @continuation_height)

            pages << []
            remaining = @continuation_height
          end
          pages.last << row
          remaining -= row.height
        end
      end

      private

      def exceeds?(height, available)
        height - available > 1e-9
      end
    end
  end
end
