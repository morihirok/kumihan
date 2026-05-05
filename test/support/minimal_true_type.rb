# frozen_string_literal: true

module MinimalTrueType
  module_function

  # Normal font-reader tests should use test/fixtures/fonts/minimal.ttf.
  # Build ad hoc binaries only for edge cases that need custom table contents.
  def build(tables)
    offset = 12 + (tables.length * 16)
    records = +""
    bodies = +""

    tables.each do |tag, body|
      records << table_record(tag, offset, body.bytesize)
      bodies << body
      offset += body.bytesize
    end

    offset_table(tables.length) + records + bodies
  end

  def offset_table(table_count)
    [0x00010000, table_count, 0, 0, 0].pack("Nnnnn")
  end

  def table_record(tag, offset, length)
    tag + [0, offset, length].pack("NNN")
  end

  def head_table(units_per_em:)
    ("\0" * 18) + [units_per_em].pack("n") + ("\0" * 34)
  end

  def hhea_table(number_of_h_metrics:)
    ("\0" * 34) + [number_of_h_metrics].pack("n")
  end

  def hmtx_table(widths, left_side_bearings: [])
    widths.map { |width| [width, 0].pack("nn") }.join + left_side_bearings.pack("n*")
  end
end
