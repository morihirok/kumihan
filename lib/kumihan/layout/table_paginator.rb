# frozen_string_literal: true

module Kumihan
  module Layout
    # Groups complete table rows into pages, preserving their order.
    class TablePaginator
      def initialize(first_height:, continuation_height:)
        @first_height = first_height
        @continuation_height = continuation_height
      end

      def paginate(rows, header: nil, repeat_header: true)
        groups = rows.map { |row| [row] }
        return paginate_groups(groups, @first_height, @continuation_height) unless header
        return paginate([header]) if groups.empty?
        return paginate_once(groups, header) unless repeat_header

        pages = paginate_groups(groups, @first_height - header.height, @continuation_height - header.height)
        pages.each { |page| page.unshift(header) unless page.empty? }
      end

      private

      def paginate_once(groups, header)
        groups.first.unshift(header)
        paginate_groups(groups, @first_height, @continuation_height)
      end

      def paginate_groups(groups, first_height, continuation_height)
        remaining = first_height
        groups.each_with_object([[]]) do |group, pages|
          height = group.sum(&:height)
          remaining = start_page(pages, height, continuation_height) if exceeds?(height, remaining)
          pages.last.concat(group)
          remaining -= height
        end
      end

      def start_page(pages, height, available)
        raise Error, "Not enough page space for table row" if exceeds?(height, available)

        pages << []
        available
      end

      def exceeds?(height, available)
        height - available > 1e-9
      end
    end
  end
end
