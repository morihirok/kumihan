# frozen_string_literal: true

require "test_helper"
require "tempfile"

class KumihanFontCidCffTest < Minitest::Test
  def test_embeds_selected_program_with_distinct_code_and_cid_maps
    with_face do |path, program|
      pdf = Kumihan.render("<p>AC</p>", font_path: path, font_indices: { regular: 0 }, subset: false)
      assert_equal program, Zlib::Inflate.inflate(referenced_stream(pdf, "FontFile3"))
      assert_includes referenced_stream(pdf, "Encoding"), "<0001> 7\n<0002> 14"
      assert_includes referenced_stream(pdf, "ToUnicode"), "<0001> <0041>\n<0002> <0043>"
      assert_includes pdf, "/W [7 [500.0] 14 [700.0]]"
      refute_includes pdf, "/CIDToGIDMap"
    end
  end

  def test_rejects_restricted_embedding_and_implicit_full_program
    with_face(flags: 2) do |path|
      assert_raises(Kumihan::Error) { Kumihan::Writer.new(font_path: path, font_indices: { regular: 0 }, subset: false) }
    end
    with_face do |path|
      assert_raises(Kumihan::Error) { Kumihan::Writer.new(font_path: path, font_indices: { regular: 0 }) }
    end
  end

  def test_reads_cid_ranges_and_character_collection
    font = parse([2, 7, 1, 14, 0].pack("Cn4"))
    assert_equal [0, 7, 8, 14], 4.times.map(&font.method(:cid))
    assert_equal "Example", font.name
    assert_equal ["Adobe", "Japan1", 6], font.ros
  end

  def test_reads_individual_cids_and_short_ranges
    assert_equal 14, parse([0, 7, 8, 14].pack("Cn3")).cid(3)
    assert_equal 14, parse([1, 7, 1, 14, 0].pack("CnCnC")).cid(3)
  end

  def test_reports_invalid_charset
    ["", "\x03", [2, 4, 8].pack("Cn2"), [0, 1, 1, 2].pack("Cn3")].each do |charset|
      assert_raises(Kumihan::Error) { parse(charset) }
    end
  end

  private

  def with_face(flags: 0)
    program = parse([0, 7, 8, 14].pack("Cn3")).data
    Tempfile.create(["cid", ".ttc"]) do |file|
      file.binmode
      file.write(collection(program, flags))
      file.flush
      yield file.path, program
    end
  end

  def face_tables(program, flags)
    fixture = Kumihan::Font::TrueTypeFile.new(fixture_path("fonts/minimal.ttf"))
    tables = fixture.tables.keys.to_h { |key| [key, fixture.table_data(key)] }
    tables.merge!("CFF " => program, "maxp" => [0x5000, 4].pack("Nn"), "OS/2" => [flags].pack("x8n"),
                  "post" => "\0" * 32)
  end

  def collection(program, flags)
    tables = face_tables(program, flags)
    header = ["ttcf", 0x10000, 1, 16].pack("a4N3")
    records = directory(tables, header.size + 12)
    [header, ["OTTO", tables.size].pack("a4nx6"), *records, *tables.values].join
  end

  def directory(tables, start)
    offset = start + (tables.size * 16)
    tables.map do |tag, data|
      MinimalTrueType.table_record(tag, offset, data.size).tap { offset += data.size }
    end
  end

  def parse(charset)
    header = [1, 0, 4, 1].pack("C*") + index("Example")
    dict = [248, 27, 248, 28, 145, 12, 30, 28, 80, 15, 28, 60, 17].pack("C8nCCnC")
    prefix = "#{header}#{index(dict)}#{index("Adobe", "Japan1")}\u0000\u0000"
    data = prefix.ljust(60, "\0") + index(*Array.new(4, "\x0e"))
    Kumihan::Font::CidCff.new(data.ljust(80, "\0") + charset, glyph_count: 4)
  end

  def index(*items)
    offsets = items.each_with_object([1]) { |item, list| list << (list.last + item.bytesize) }
    [items.size, 1, *offsets].pack("nC*") + items.join
  end
end
