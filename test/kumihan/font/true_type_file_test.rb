# frozen_string_literal: true

require "tempfile"
require "test_helper"

class KumihanFontTrueTypeFileTest < Minitest::Test
  def test_reads_table_directory
    with_true_type_file("head" => head_table(units_per_em: 1000), "cmap" => "cmap-data") do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 0x00010000, font.scaler_type
      assert font.table?("head")
      assert font.table?("cmap")
      refute font.table?("name")
    end
  end

  def test_reads_table_data
    with_true_type_file("head" => head_table(units_per_em: 1000), "cmap" => "cmap-data") do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal "cmap-data", font.table_data("cmap")
    end
  end

  def test_reads_units_per_em_from_head_table
    with_true_type_file("head" => head_table(units_per_em: 2048)) do |path|
      font = Kumihan::Font::TrueTypeFile.new(path)

      assert_equal 2048, font.units_per_em
    end
  end

  private

  def with_true_type_file(tables)
    Tempfile.create(["kumihan-font", ".ttf"]) do |file|
      file.binmode
      file.write(true_type_data(tables))
      file.flush

      yield file.path
    end
  end

  def true_type_data(tables)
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
end
