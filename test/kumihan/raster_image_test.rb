# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class KumihanRasterImageTest < Minitest::Test
  def test_auto_side_column_uses_intrinsic_png_width
    header = [200, 80, 8, 2, 0, 0, 0].pack("NNCCCCC")
    pixels = Zlib.deflate([0, *([0, 0, 255] * 200)].pack("C*") * 80)
    image = Kumihan::RasterImage::PNG + chunk("IHDR", header) + chunk("IDAT", pixels) + chunk("IEND", "")
    page = image_column('<p><img src="logo"></p>', image_resolver: ->(_) { image })
    assert_includes page, "150 0 0 60 122 690 cm"
    assert_includes page, "122 678 Td"
  end

  def test_auto_side_column_measures_wrapped_image_with_paragraph_padding
    page = image_column('<p style="padding:0 3pt"><img src="logo" width="80"></p>')
    assert_includes page, "60 0 0 30 209 720 cm"
    assert_includes page, "206 708 Td"
    assert_includes page, "72 738 Td"
  end

  def test_auto_side_column_uses_text_width_when_image_is_smaller
    page = image_column('<img src="logo" style="width:20px">')
    assert_includes page, "15 0 0 7.5 248 742.5 cm"
    assert_includes page, "248 730.5 Td"
  end

  def test_auto_side_column_respects_image_limits_and_width_fitting
    page = image_column('<img src="logo" style="width:200px;max-width:150px;max-height:40px">', fit_to_width: true)
    assert_includes page, "60 0 0 30 212 720 cm"
    assert_equal 1, page.scan(" Do Q").size
  end

  def image_column(image, image_resolver: ->(_) { png }, **)
    html = <<~HTML
      <div><div style="float:left"><p>1</p></div><div style="float:right">#{image}<p>請求</p></div></div>
    HTML
    css = "body,p {margin:0;line-height:18pt}"
    pdf = Kumihan.render(html, css:, font_path:, html_defaults: :browser, width: 200, y: 750,
                               image_resolver:, **)
    pdf_page_contents(pdf).first
  end

  def test_width_trials_do_not_duplicate_images_pages_or_css_warnings
    calls = []
    warnings = []
    pages = pdf_page_contents(fitted_report(calls, warnings))
    assert_equal 2, pages.size
    assert_equal 1, pages.join.scan(" Do Q").size
    assert_equal 2, pages.join.scan(" 7.5 Tf").size
    assert_equal ["mark"], calls
    assert_equal 1, warnings.size
  end

  def fitted_report(calls, warnings)
    html = '<img src="mark"><p style="page-break-after:always;unknown:5">1</p>' \
           '<div style="width:160pt"><p>2</p></div>'
    resolver = lambda do |key|
      calls << key
      png
    end
    Kumihan.render(html, font_path:, width: 100, zoom: 1.25, fit_to_width: true, image_resolver: resolver,
                         unsupported_css: :warn, on_warning: ->(warning) { warnings << warning })
  end

  def test_block_image_uses_intrinsic_width_during_column_allocation
    html = '<table><tr><td><img src="logo"></td><td>111</td></tr></table>'
    css = "table {border-spacing:0} td {padding:4pt} img {display:block;width:100%}"
    pdf = Kumihan.render(html, font_path:, html_defaults: :browser, css:, width: 160, images: { "logo" => png })
    page = pdf_page_contents(pdf).first
    width = page.match(/([\d.]+) 0 0 [\d.]+ [\d.]+ [\d.]+ cm/)[1].to_f
    assert_operator width, :<, 60
    assert_operator width, :>, 2
  end

  def test_browser_image_width_uses_the_final_cell_width_and_css_limit
    html = '<table><tr><td><img src="logo"></td></tr></table>'
    css = "body {margin:0} table {border-spacing:0} td {padding:5pt}" \
          "img {width:100%; height:auto; max-width:70pt; display:block}"
    options = { font_path:, html_defaults: :browser, css:, images: { "logo" => png } }
    small = Kumihan.render(html, width: 50, **options)
    large = Kumihan.render(html, width: 150, **options)
    assert_includes pdf_page_contents(small).first, "40 0 0 20 "
    assert_includes pdf_page_contents(large).first, "70 0 0 35 "
  end

  def test_tall_cell_moves_an_indivisible_image_to_the_next_page
    html = '<table><tr><td>1<br>2<br><img src="logo" width="80"></td></tr></table>'
    options = { font_path: font_path, images: { "logo" => png }, page_height: 100,
                page_margin_top: 25, page_margin_bottom: 25 }
    pages = pdf_page_contents(Kumihan.render(html, **options))
    assert_equal 2, pages.size
    refute_includes pages.first, "/Im1 Do"
    assert_equal 1, pages.last.scan("/Im1 Do").size
    assert_includes pages.last, "60 0 0 30 76 45 cm"
  end

  def test_cell_images_align_to_the_text_baseline_and_reserve_width
    html = '<table><tr><td><img src="logo" width="80">1</td></tr></table>'
    options = { font_path: font_path, images: { "logo" => png } }
    page = pdf_page_contents(Kumihan.render(html, **options)).first

    assert_includes page, "60 0 0 30 76 686 cm"
    assert_includes page, "136 686 Td"
    assert_raises(Kumihan::Error) { Kumihan.render(html, width: 50, **options) }
  end

  def test_image_max_width_uses_cell_content_width
    html = '<table><tr><td><img src="logo" width="80" style="max-width:100%"></td><td>1</td></tr></table>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, images: { "logo" => png }, width: 100)).first

    assert_includes page, "42 0 0 21 76 695 cm"
  end

  def test_adjacent_cell_images_wrap_without_merging_or_repeating
    html = '<table><tr><td><img src="logo" width="80"><img src="logo" width="80"></td></tr></table>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, images: { "logo" => png }, width: 80)).first

    assert_equal 2, page.scan("60 0 0 30 76 ").size
  end

  def test_image_shares_a_line_with_text_and_br_starts_a_new_line
    html = '<p>請<img src="logo" width="80"><br>書</p>'
    page = pdf_page_contents(Kumihan.render(html, font_path:, images: { "logo" => png })).first
    assert_includes page, "72 696 Td"
    assert_includes page, "60 0 0 30 84 678 cm"
    assert_includes page, "72 666 Td"
  end

  def test_right_floating_column_can_contain_a_logo_and_a_label
    html = <<~HTML
      <div style="float: right; width: 60pt"><img src="logo" width="80"><p>1</p></div>
      <h1>2</h1><p>3</p>
    HTML
    page = pdf_page_contents(Kumihan.render(html, font_path:, images: { "logo" => png }, width: 200)).first
    assert_includes page, "60 0 0 30 212 690 cm"
    assert_includes page, "212 666 Td"
    assert_includes page, "72 679.92 Td"
    assert_includes page, "72 627.6 Td"
  end

  def test_full_width_limit_does_not_overflow_due_to_rounding
    html = '<img src="logo" width="764" style="max-width: 100%">'
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png }, width: 450)

    assert_includes pdf_page_contents(pdf).first, "450 0 0 225 72 495 cm"
  end

  def test_limits_image_to_parent_content_width_before_alignment
    html = <<~HTML
      <style>img.logo { max-width: 50% }</style>
      <div style="width: 100pt; padding: 5pt">
        <p style="text-align: right"><img class="logo" src="logo" width="800"></p>
      </div>
    HTML
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png })

    assert_includes pdf_page_contents(pdf).first, "50 0 0 25 127 678 cm"
  end

  def test_applies_tighter_limit_once_at_zoom_without_enlarging_small_images
    html = <<~HTML
      <style>img { max-width: 80px; max-height: 40pt }</style>
      <img src="logo" width="800" style="max-height: 10pt">
      <img src="logo">
    HTML
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png }, zoom: 2)
    page = pdf_page_contents(pdf).first

    assert_includes page, "40 0 0 20 72 700 cm"
    assert_includes page, "3 0 0 1.5 72 698.5 cm"
  end

  def test_rejects_relative_max_height_and_limits_on_paragraphs
    ['<img src="logo" style="max-height: 50%">', '<p style="max-width: 50%">1</p>'].each do |html|
      assert_raises(Kumihan::Error) { Kumihan.render(html, font_path:, images: { "logo" => png }) }
    end
  end

  def test_zoom_scales_intrinsic_and_explicit_image_sizes
    html = %(<img src="logo"><img src="logo" width="80">)
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png }, zoom: 2)
    page = pdf_page_contents(pdf).first

    assert_includes page, "3 0 0 1.5 72 718.5 cm"
    assert_includes page, "120 0 0 60 72 658.5 cm"
  end

  def test_reuses_a_transparent_logo_at_different_sizes
    html = '<p style="text-align: right"><img src="logo" width="80"></p><img src="logo" height="10"/>'
    pdf = Kumihan.render(html, font_path:, images: { "logo" => png })
    page = pdf_page_contents(pdf).first

    assert_equal 2, pdf.scan("/Subtype /Image").length
    assert_includes pdf, "/SMask "
    assert_includes page, "60 0 0 30 462 678 cm /Im1 Do"
    assert_includes page, "15 0 0 7.5 72 658.5 cm /Im1 Do"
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
