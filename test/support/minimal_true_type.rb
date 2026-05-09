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

  def cmap_format4_table(mappings)
    subtable = cmap_format4_subtable(mappings)

    [0, 1, 3, 1, 12].pack("nnnnN") + subtable
  end

  def cmap_format4_table_with_glyph_id_array(start_code:, glyph_ids:, id_delta: 0)
    subtable = cmap_format4_subtable_with_glyph_id_array(
      start_code:,
      glyph_ids:,
      id_delta:
    )

    [0, 1, 3, 1, 12].pack("nnnnN") + subtable
  end

  def cmap_format4_subtable(mappings)
    segments = cmap_segments(mappings)
    segment_count = segments.length
    body = cmap_format4_body(segments)

    [4, 14 + body.bytesize, 0, segment_count * 2, 0, 0, 0].pack("n*") + body
  end

  def cmap_format4_subtable_with_glyph_id_array(start_code:, glyph_ids:, id_delta:)
    segment_count = 2
    body = [
      [start_code + glyph_ids.length - 1, 0xffff].pack("n*"),
      [0].pack("n"),
      [start_code, 0xffff].pack("n*"),
      [id_delta & 0xffff, 1].pack("n*"),
      [4, 0].pack("n*"),
      glyph_ids.pack("n*")
    ].join

    [4, 14 + body.bytesize, 0, segment_count * 2, 0, 0, 0].pack("n*") + body
  end

  def cmap_segments(mappings)
    mappings.map do |codepoint, glyph_id|
      { start_code: codepoint, end_code: codepoint, id_delta: glyph_id - codepoint }
    end + [{ start_code: 0xffff, end_code: 0xffff, id_delta: 1 }]
  end

  def cmap_format4_body(segments)
    [
      segments.map { |segment| segment[:end_code] }.pack("n*"),
      [0].pack("n"),
      segments.map { |segment| segment[:start_code] }.pack("n*"),
      segments.map { |segment| segment[:id_delta] & 0xffff }.pack("n*"),
      ([0] * segments.length).pack("n*")
    ].join
  end
end
