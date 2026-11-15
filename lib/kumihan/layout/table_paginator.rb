# frozen_string_literal: true

module Kumihan
  module Layout
    # Groups complete table rows into pages, preserving their order.
    class TablePaginator
      def initialize(first_height:, continuation_height:)
        @first_height = first_height
        @continuation_height = continuation_height
      end

      def paginate(rows, header: nil)
        return paginate_rows(rows, @first_height, @continuation_height) unless header
        return paginate([header]) if rows.empty?

        pages = paginate_rows(rows, @first_height - header.height, @continuation_height - header.height)
        pages.each { |page| page.unshift(header) unless page.empty? }
      end

      private

      def paginate_rows(rows, first_height, continuation_height)
        remaining = first_height
        rows.each_with_object([[]]) do |row, pages|
          if exceeds?(row.height, remaining)
            raise Error, "Not enough page space for table row" if exceeds?(row.height, continuation_height)

            pages << []
            remaining = continuation_height
          end
          pages.last << row
          remaining -= row.height
        end
      end

      def exceeds?(height, available)
        height - available > 1e-9
      end
    end
  end
end
