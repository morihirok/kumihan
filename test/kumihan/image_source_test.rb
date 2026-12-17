# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class KumihanImageSourceTest < Minitest::Test
  Source = Kumihan::Html::ImageSource

  def test_local_paths_require_explicit_root
    assert_raises(Kumihan::Error) { Source.new.fetch(__FILE__) }
  end

  def test_nil_resolver_result_falls_back_to_root
    Dir.mktmpdir do |root|
      File.binwrite(File.join(root, "file"), "bytes")
      source = Source.new(asset_root: Pathname(root), image_resolver: ->(_) {})

      assert_equal "bytes", source.fetch("file")
      assert_equal "bytes", source.fetch("/file")
      assert_raises(Kumihan::Error) { source.fetch("missing") }
      assert_raises(Kumihan::Error) { source.fetch("/") }
    end
  end

  def test_rejects_traversal_and_symlink_to_sibling_with_common_prefix
    Dir.mktmpdir do |base|
      Dir.mkdir(File.join(base, "assets"))
      root = File.join(base, "assets")
      outside = File.join(base, "assets-other")
      File.binwrite(outside, "bytes")
      File.symlink(outside, File.join(root, "external"))
      source = Source.new(asset_root: root)

      assert_raises(Kumihan::Error) { source.fetch("../assets-other") }
      assert_raises(Kumihan::Error) { source.fetch("external") }
    end
  end

  def test_rejects_urls_and_malformed_data
    source = Source.new(asset_root: __dir__)
    invalid = %w[https://example.org/a //example.org/a file:///a data:image/png;base64,@@ data:image/jpeg;base64,YQ==]
    invalid.each do |src|
      assert_raises(Kumihan::Error) { source.fetch(src) }
    end
  end

  def test_limits_file_size
    Dir.mktmpdir do |root|
      File.open(File.join(root, "large"), "wb") { |file| file.truncate(Source::MAX_BYTES + 1) }
      error = assert_raises(Kumihan::Error) { Source.new(asset_root: root).fetch("large") }

      assert_includes error.message, "10 MiB"
    end
  end
end
