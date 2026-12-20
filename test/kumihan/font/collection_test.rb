# frozen_string_literal: true

require "test_helper"
require "tempfile"

class KumihanFontCollectionTest < Minitest::Test
  def test_reads_face_directory_and_absolute_table_offsets
    with_collection do |path|
      first = Kumihan::Font::TrueTypeFile.new(path, face_index: 0)
      second = Kumihan::Font::TrueTypeFile.new(path, face_index: 1)
      assert_equal 1000, first.units_per_em
      assert_equal 2048, second.units_per_em
      assert_equal 0x4f54544f, second.scaler_type
    end
  end

  def test_requires_an_explicit_valid_face
    with_collection do |path|
      [nil, -1, 2, 0.5].each do |index|
        assert_raises(Kumihan::Error) { Kumihan::Font::TrueTypeFile.new(path, face_index: index) }
      end
    end
  end

  def test_rejects_face_offset_outside_collection
    with_collection(second: 999) do |path|
      assert_raises(Kumihan::Error) { Kumihan::Font::TrueTypeFile.new(path, face_index: 1) }
    end
  end

  private

  def with_collection(second: 48)
    Tempfile.create(["collection", ".ttc"]) do |file|
      file.binmode
      file.write(["ttcf", 0x10000, 2, 20, second].pack("a4N4"))
      file.write(directory(0x10000, 76) + directory(0x4f54544f, 96))
      file.write([1000, 2048].pack("x18nx18n"))
      file.flush
      yield file.path
    end
  end

  def directory(type, offset)
    [type, 1, "head", 0, offset, 20].pack("Nnx6a4N3")
  end
end
