# frozen_string_literal: true

module Kumihan
  module Layout
    # Groups table rows into pages, preserving their order.
    class TablePaginator
      def initialize(first_height:, continuation_height:, end_inset: 0)
        @end_inset = end_inset
        @first_height = first_height
        @continuation_height = continuation_height
      end

      def paginate(rows, header: nil, repeat_header: true, footer: nil)
        return paginate_body(rows, header, repeat_header) unless footer

        body = TablePaginator.new(end_inset: @end_inset, first_height: @first_height - footer.height,
                                  continuation_height: @continuation_height - footer.height)
        pages = body.paginate(rows, header:, repeat_header:)
        pages.each { |page| page << footer unless page.empty? }
      end

      private

      def paginate_body(rows, header, repeat_header)
        groups = rows.map { |row| [row] }
        return paginate_groups(groups, @first_height, @continuation_height) unless header
        return paginate([header]) if groups.empty?
        return paginate_once(groups, header) unless repeat_header

        pages = paginate_groups(groups, @first_height - header.height, @continuation_height - header.height)
        pages.each { |page| page.unshift(header) unless page.empty? }
      end

      def paginate_once(groups, header)
        groups.first.unshift(header)
        paginate_groups(groups, @first_height, @continuation_height)
      end

      def paginate_groups(groups, first_height, continuation_height)
        remaining = first_height
        groups.each_with_object([[]]) do |group, pages|
          remaining = start_page(pages, 0, continuation_height) if forced_break?(group.last, pages.last)
          parts = split_group(group, remaining, continuation_height)
          inset = group.equal?(groups.last) ? @end_inset : 0
          remaining = place_parts(parts, pages, remaining, continuation_height, inset)
        end
      end

      def place_parts(parts, pages, remaining, available, inset)
        parts.each_with_index do |part, index|
          height = part.sum(&:height)
          height += inset if part.equal?(parts.last)
          remaining = start_page(pages, height, available) if index.positive? || exceeds?(height, remaining)
          pages.last.concat(part)
          remaining -= height
        end
        remaining
      end

      def forced_break?(row, page)
        row.respond_to?(:break_before) && row.break_before && !page.empty?
      end

      def split_group(group, remaining, available)
        row = group.last
        header = group[0...-1]
        space = header.sum(&:height)
        return [group] unless row.respond_to?(:fragments) && exceeds?(row.height + space, [remaining, available].max)

        first, *rest = row.fragments(remaining - space, available, first_limit: available - space)
        [header + [first], *rest.map { |part| [part] }]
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
