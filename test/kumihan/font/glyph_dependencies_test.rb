# frozen_string_literal: true

require "test_helper"

class KumihanGlyphDependenciesTest < Minitest::Test
  # Synthetic records cover nested references and the variable-length component flags.
  Records = Data.define(:records) do
    def glyph_data(glyph_id)
      records.fetch(glyph_id)
    end
  end

  def test_collects_nested_shared_components_and_notdef
    first = component(0x0029, 2, 6) + component(0x0040, 3, 6)
    nested = component(0x00a0, 3, 10) + component(0, 4, 2)
    records = ["", composite(first), composite(nested), "", ""]

    assert_equal Set[0, 1, 2, 3, 4], dependencies(records).collect([1, 1])
  end

  def test_does_not_follow_a_reference_twice
    assert_equal Set[0, 1], dependencies(["", composite(component(0, 1, 2))]).collect([1])
  end

  def test_rejects_truncated_or_conflicting_component_fields
    ["x", composite(""), composite(component(1, 0, 2)), composite(component(0xc0, 0, 8))].each do |record|
      assert_raises(Kumihan::Error) { dependencies([record]).collect([]) }
    end
  end

  private

  def dependencies(records)
    Kumihan::Font::GlyphDependencies.new(Records.new(records))
  end

  def component(flags, glyph_id, size)
    [flags, glyph_id].pack("nn") + ("\0" * size)
  end

  def composite(body)
    [-1, 0, 0, 0, 0].pack("s>*") + body
  end
end
