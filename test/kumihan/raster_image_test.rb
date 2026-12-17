# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class KumihanRasterImageTest < Minitest::Test
  def test_zoom_scales_intrinsic_and_explicit_image_sizes
    html = %(<img src="logo"><img src="logo" width="80">)
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png }, zoom: 2)
    page = pdf_page_contents(pdf).first

    assert_includes page, "3 0 0 1.5 72 718.5 cm"
    assert_includes page, "120 0 0 60 72 646.5 cm"
  end

  def test_reuses_a_transparent_logo_at_different_sizes
    html = '<p style="text-align: right"><img src="logo" width="80"></p><img src="logo" height="10"/>'
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png })
    page = pdf_page_contents(pdf).first

    assert_equal 2, pdf.scan("/Subtype /Image").length
    assert_includes pdf, "/SMask "
    assert_includes page, "60 0 0 30 462 690 cm /Im1 Do"
    assert_includes page, "15 0 0 7.5 72 676.5 cm /Im1 Do"
  end

  def test_rejects_missing_and_invalid_image_data
    html = '<img src="logo"/>'
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:) }
    ["", png.chop, "\xff\xd8\xff\xd9".b].each do |data|
      assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, images: { "logo" => data }) }
    end
  end

  def test_embedded_png_needs_no_root
    uri = "data:image/png;base64,#{[png].pack("m0")}"
    pdf = Kumihan.render(%(<p><img src="#{uri}"></p>), font_path:)

    assert_includes pdf, "/Subtype /Image"
  end

  def test_resolver_runs_once_and_explicit_images_win
    calls = []
    resolver = lambda { |src|
      calls << src
      png
    }
    html = '<img src="a"><img src="b"><img src="b">'
    pdf = Kumihan.render(html, font_path:, images: { "a" => png }, image_resolver: resolver)

    assert_equal ["b"], calls
    assert_equal 3, pdf_page_contents(pdf).first.scan(" Do Q").size
  end

  def test_cli_reads_root_relative_images
    Dir.mktmpdir do |root|
      File.binwrite(File.join(root, "logo.png"), png)
      input = File.join(root, "report.html")
      output = File.join(root, "report.pdf")
      File.write(input, '<img src="/logo.png">')
      cli = Kumihan::CLI.new(stdout: StringIO.new, stderr: StringIO.new)

      assert_equal 0, cli.run([output, "--html", input, "--font", font_path, "--asset-root", root])
      assert_includes File.binread(output), "/Subtype /Image"
    end
  end

  private

  def font_path
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end

  def png
    header = [2, 1, 8, 6, 0, 0, 0].pack("NNCCCCC")
    pixels = [0, 255, 0, 0, 255, 0, 0, 255, 128].pack("C*")
    Kumihan::RasterImage::PNG + chunk("IHDR", header) + chunk("IDAT", Zlib.deflate(pixels)) + chunk("IEND", "")
  end

  def chunk(name, data)
    [data.bytesize].pack("N") + name + data + [Zlib.crc32(name + data)].pack("N")
  end
end
