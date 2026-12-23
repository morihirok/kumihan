# frozen_string_literal: true

require "stringio"
require "tmpdir"
require "test_helper"

class KumihanCLITest < Minitest::Test
  def test_fit_to_width_is_opt_in_and_rescales_the_entire_document
    html = '<p>1</p><div style="width:800px;margin:0 auto"><p>2</p></div>'
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path: japanese_font) }
    pdf = Kumihan.render(html, font_path: japanese_font, fit_to_width: true)
    assert_equal Kumihan.render(html, font_path: japanese_font, zoom: 0.75), pdf
    assert_equal pdf, render_html(html, "--fit-to-width")
    assert_cli_error("unused.pdf", "--fit-to-width requires --html", "--fit-to-width")
  end

  def test_fit_preserves_print_margins_and_uses_the_widest_box
    html = "<style>@page {margin:20pt} body,p {margin:0}</style>" \
           '<div style="width:110pt">1</div><div style="width:160pt">2</div>'
    pdf = Kumihan.render(html, page_width: 160, font_path: japanese_font, fit_to_width: true)
    assert_equal Kumihan.render(html, page_width: 160, font_path: japanese_font, zoom: 0.75), pdf
  end

  def test_fit_never_enlarges_or_masks_errors
    html = '<div style="width:100pt">1</div>'
    options = { font_path: japanese_font, zoom: 1.25, width: 125 }
    assert_equal Kumihan.render(html, **options), Kumihan.render(html, **options, fit_to_width: true)
    assert_raises(Kumihan::Error) { Kumihan.render(html, **options, fit_to_width: "true") }
    assert_raises(Kumihan::Error) { Kumihan.render(html, font_path: japanese_font, width: 49, fit_to_width: true) }
    error = assert_raises(Kumihan::Error) { Kumihan.render("<unknown/>", **options, fit_to_width: true) }
    assert_includes error.message, "Unsupported"
  end

  def test_browser_origin_matches_top_margin_unless_y_is_explicit
    html = '<p style="margin:0">1</p>'
    options = ["--html-defaults", "browser", "--page-margin-top", "10mm"]
    expected = Kumihan.render(html, font_path: japanese_font, html_defaults: :browser, page_margin_top: "10mm")
    assert_equal expected, render_html(html, *options)
    assert_includes pdf_page_contents(expected).first, "78 795.54 Td"
    assert_includes pdf_page_contents(render_html(html, *options, "--y", "720")).first, "78 702 Td"
  end

  def test_writes_pdf_file
    output = File.expand_path("../tmp/cli-test.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "CLI Output")

    assert_equal 0, result[:status]
    assert_empty result[:stderr]
    assert_includes result[:stdout], "Wrote #{output}"

    assert_pdf_file_includes(output, "(CLI Output) Tj")
  ensure
    FileUtils.rm_f(output)
  end

  def test_help_option_writes_help_without_pdf
    result = run_cli("--help")

    assert_equal 0, result[:status]
    assert_empty result[:stderr]
    assert_includes result[:stdout], "Usage:"
    assert_includes result[:stdout], "kumihan [OUTPUT] [options]"
  end

  def test_reports_an_output_path_that_is_a_directory
    Dir.mktmpdir do |dir|
      result = run_cli(dir)

      assert_equal 1, result[:status]
      assert_empty result[:stdout]
      assert_includes result[:stderr], "Cannot write PDF output"
      assert_equal 1, result[:stderr].lines.size
    end
  end

  def test_debug_shapes_option_draws_line_and_rectangle
    output = File.expand_path("../tmp/cli-debug-shapes.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--debug-shapes")

    assert_equal 0, result[:status]
    debug_shape_commands.each { |command| assert_pdf_file_includes(output, command) }
  ensure
    FileUtils.rm_f(output)
  end

  def test_second_page_option_adds_page
    output = File.expand_path("../tmp/cli-second-page.pdf", __dir__)
    FileUtils.rm_f(output)

    result = run_cli(output, "--text", "First", "--second-page", "Second")

    assert_equal 0, result[:status]
    pdf = File.binread(output)
    assert_equal 2, pdf_page_count(pdf)
    assert_pdf_stream_includes pdf, 0, "(First) Tj"
    assert_pdf_stream_includes pdf, 1, "(Second) Tj"
  ensure
    FileUtils.rm_f(output)
  end

  def test_font_option_writes_japanese_text
    Dir.mktmpdir do |dir|
      output = File.join(dir, "japanese.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "<000100020003> Tj")
    end
  end

  def test_reports_a_missing_glyph_without_writing_a_pdf
    Dir.mktmpdir do |dir|
      output = File.join(dir, "missing-glyph.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u2603")

      assert_equal 1, result[:status]
      assert_includes result[:stderr], "U+2603"
      refute_path_exists output
    end
  end

  def test_width_option_draws_wrapped_text_on_separate_baselines
    Dir.mktmpdir do |dir|
      output = File.join(dir, "wrapped.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8", "--width", "24")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "72 720 Td <00010002> Tj")
      assert_pdf_file_includes(output, "72 705.6 Td <0003> Tj")
    end
  end

  def test_applies_alignment_and_line_height_to_text_box
    Dir.mktmpdir do |dir|
      output = File.join(dir, "aligned.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8",
                       "--width", "30", "--align", "center", "--line-height", "20")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "75 720 Td <00010002> Tj")
      assert_pdf_file_includes(output, "81 700 Td <0003> Tj")
    end
  end

  def test_block_option_stacks_paragraphs_after_wrapped_text
    Dir.mktmpdir do |dir|
      output = File.join(dir, "blocks.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8",
                       "--width", "24", "--line-height", "20", "--block", "123", "--block", "No.")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "72 680 Td <000400050006> Tj")
      assert_pdf_file_includes(output, "72 660 Td <000700080009> Tj")
    end
  end

  def test_block_box_options_draw_scoped_borders_and_inset_text
    Dir.mktmpdir do |dir|
      output = File.join(dir, "bordered.pdf")
      result = run_cli(output, "--font", japanese_font, "--text", "\u8acb\u6c42\u66f8", "--block", "123",
                       "--width", "24", "--line-height", "20", "--margin", "3", "--padding", "4", "--border", "2")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "q 2 w 76 678 34 50 re S Q")
      assert_pdf_file_includes(output, "81 711 Td <00010002> Tj")
      assert_pdf_file_includes(output, "81 653 Td <000400050006> Tj")
    end
  end

  def test_table_options_draw_fixed_columns_and_wrapped_rows
    Dir.mktmpdir do |dir|
      output = File.join(dir, "table.pdf")
      result = run_cli(output, "--font", japanese_font, "--columns", "32,40",
                       "--row", "\u8acb\u6c42\u66f8|123", "--row", "No.|")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "72 683.2 32 36.8 re S")
      assert_pdf_file_includes(output, "76 689.6 Td <0003> Tj")
      assert_pdf_file_includes(output, "104 660.8 40 22.4 re S")
    end
  end

  def test_table_moves_a_wrapped_row_as_a_unit_to_the_next_page
    Dir.mktmpdir do |dir|
      output = File.join(dir, "table-pages.pdf")
      result = run_cli(output, "--font", japanese_font, "--columns", "32,40", "--y", "124",
                       "--row", "No.|123", "--row", "\u8acb\u6c42\u66f8|12")
      pdf = File.binread(output)

      assert_equal 0, result[:status], result[:stderr]
      assert_equal [%w[000100020003 000400050006], %w[00070008 0009 00040005]], encoded_pages(pdf)
    end
  end

  def test_repeats_a_table_header_after_a_page_break
    Dir.mktmpdir do |dir|
      output = File.join(dir, "table-header.pdf")
      result = run_cli(output, "--font", japanese_font, "--columns", "32,40", "--y", "130",
                       "--header", "No.|1", "--row", "2|3", "--row", "\u8acb\u6c42\u66f8|12")

      assert_equal 0, result[:status], result[:stderr]
      pdf = File.binread(output)
      expected = [%w[000100020003 0004 0005 0006], %w[000100020003 0004 00070008 0009 00040005]]
      assert_equal expected, encoded_pages(pdf)
    end
  end

  def test_warns_about_unsupported_css_on_stderr
    Dir.mktmpdir do |dir|
      input = File.join(dir, "report.html")
      output = File.join(dir, "report.pdf")
      File.write(input, %(<p style="zoom: 1">1</p>))
      result = run_cli(output, "--font", japanese_font, "--html", input, "--unsupported-css", "warn")

      assert_equal 0, result[:status]
      assert_includes result[:stderr], "zoom"
      assert_path_exists output
    end
  end

  def test_external_css_matches_ruby_api
    Dir.mktmpdir do |dir|
      path = File.join(dir, "report.css")
      css = "p { font-size: 15pt }"
      File.write(path, css)
      pdf = render_html("<p>1</p>", "--css", path, "--zoom", "1.2")

      assert_equal Kumihan.render("<p>1</p>", font_path: japanese_font, css:, zoom: 1.2), pdf
      assert_includes pdf_page_contents(pdf).first, "18 Tf 72 684 Td"
    end
  end

  def test_html_zoom_matches_ruby_api
    html = "<p>1</p>"
    pdf = render_html(html, "--zoom", "1.28")

    assert_equal Kumihan.render(html, font_path: japanese_font, zoom: 1.28), pdf
    assert_includes pdf_page_contents(pdf).first, "15.36 Tf 72 689.28 Td"
  end

  def test_physical_page_units_match_the_ruby_api
    html = "<p>1</p>"
    pdf = render_html(html, "--page-width", "80mm", "--page-height", "19cm",
                      "--page-margin-top", "1in", "--page-margin-bottom", "96px")
    expected = Kumihan.render(html, font_path: japanese_font, page_width: "80mm", page_height: "190mm")

    assert_equal expected, pdf
    assert_includes pdf, "/MediaBox [0 0 226.77 538.58]"
  end

  def test_rejects_invalid_page_units
    assert_cli_error("tmp/invalid-unit.pdf", "Page dimensions", "--page-width", "80em")
    assert_cli_error("tmp/invalid-unit.pdf", "Page margins", "--page-margin-top", "-1mm")
  end

  def test_no_subset_matches_full_font_ruby_api
    html = "<p>1</p>"
    full = render_html(html, "--no-subset")

    assert_equal Kumihan.render(html, font_path: japanese_font, subset: false), full
    refute_equal render_html(html), full
  end

  def test_browser_defaults_match_ruby_api
    html = "<p>1<br>2</p>"
    expected = Kumihan.render(html, font_path: japanese_font, html_defaults: :browser)
    assert_equal expected, render_html(html, "--html-defaults", "browser")
    refute_equal expected, render_html(html)
  end

  def test_html_option_renders_a_heading_and_table
    Dir.mktmpdir do |dir|
      input = File.join(dir, "report.html")
      output = File.join(dir, "report.pdf")
      File.write(input, "<h1>\u8acb\u6c42\u66f8</h1><table><tr><td>123</td></tr></table>")

      result = run_cli(output, "--font", japanese_font, "--html", input)

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "/F1 24 Tf 72 679.92 Td <000100020003> Tj")
      assert_pdf_file_includes(output, "72 636.64 450 22.4 re S")
    end
  end

  def test_html_inline_styles_control_font_size_alignment_and_baseline_spacing
    Dir.mktmpdir do |dir|
      input = File.join(dir, "styled.html")
      output = File.join(dir, "styled.pdf")
      File.write(input, '<p style="font-size: 24pt; line-height: 40pt; text-align: right">' \
                        "\u8acb\u6c42<br />\u66f8</p>")
      result = run_cli(output, "--font", japanese_font, "--html", input, "--width", "96")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "/F1 24 Tf 120 672 Td <00010002> Tj")
      assert_pdf_file_includes(output, "/F1 24 Tf 144 632 Td <0003> Tj")
    end
  end

  def test_html_draws_css_box_and_unequal_columns
    Dir.mktmpdir do |dir|
      input = File.join(dir, "boxes.html")
      output = File.join(dir, "boxes.pdf")
      File.write(input, styled_report)
      result = run_cli(output, "--font", japanese_font, "--html", input, "--width", "140")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "q 1.5 w 75.75 677.95 33.5 38.3 re S Q")
      assert_pdf_file_includes(output, "72 651.8 32 22.4 re S")
      assert_pdf_file_includes(output, "104 651.8 108 22.4 re S")
    end
  end

  def test_html_aligns_header_and_each_wrapped_cell_line
    Dir.mktmpdir do |dir|
      input = File.join(dir, "cells.html")
      output = File.join(dir, "cells.pdf")
      File.write(input, aligned_table)
      result = run_cli(output, "--font", japanese_font, "--html", input, "--width", "32")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "82 704 Td <0001> Tj")
      assert_pdf_file_includes(output, "76 681.6 Td <00020003> Tj")
      assert_pdf_file_includes(output, "88 667.2 Td <0001> Tj")
    end
  end

  def test_html_stylesheet_reaches_pdf_layout
    Dir.mktmpdir do |dir|
      input = File.join(dir, "stylesheet.html")
      output = File.join(dir, "stylesheet.pdf")
      File.write(input, stylesheet_report)
      result = run_cli(output, "--font", japanese_font, "--html", input, "--width", "96")

      assert_equal 0, result[:status], result[:stderr]
      assert_pdf_file_includes(output, "/F1 24 Tf 120 672 Td <00010002> Tj")
      assert_pdf_file_includes(output, "/F1 24 Tf 144 632 Td <0003> Tj")
    end
  end

  def test_html_continues_below_a_table_on_the_same_page
    pdf = render_html("<table><tr><td>No.</td></tr></table><p>123</p>")

    assert_equal 1, pdf_page_count(pdf)
    assert_includes pdf, "72 673.6 Td <000400050006> Tj"
  end

  def test_html_continues_below_a_table_on_its_last_page
    source = <<~HTML
      <table>
        <thead><tr><th>No.</th></tr></thead>
        <tr><td>1</td></tr><tr><td>\u8acb\u6c42\u66f8</td></tr>
      </table>
      <p>123</p>
    HTML
    pdf = render_html(source, "--y", "124", "--width", "32")

    expected = [%w[000100020003 0004], %w[000100020003 00050006 0007 000400080009]]
    assert_equal expected, encoded_pages(pdf)
  end

  def test_html_moves_a_paragraph_when_it_does_not_fit_after_a_table
    pdf = render_html("<table><tr><td>No.</td></tr></table><p>123</p>", "--y", "110")

    assert_equal 2, pdf_page_count(pdf)
    assert_includes pdf, "72 757.89 Td <000400050006> Tj"
  end

  def test_html_coalesces_explicit_breaks_and_skips_empty_edge_pages
    pdf = render_html(<<~HTML)
      <p style="page-break-before: always; page-break-after: always">1</p>
      <p style="page-break-before: always; page-break-after: always">2</p>
    HTML

    assert_equal 2, pdf_page_count(pdf)
    assert_includes pdf, "72 696 Td <0001> Tj"
    assert_includes pdf, "72 745.89 Td <0002> Tj"
  end

  def test_html_page_break_after_table_moves_the_following_paragraph
    pdf = render_html(<<~HTML)
      <style>.summary { page-break-after: always }</style>
      <table class="summary"><tr><td>No.</td></tr></table><p>123</p>
    HTML

    assert_equal 2, pdf_page_count(pdf)
    assert_includes pdf, "72 745.89 Td <000400050006> Tj"
  end

  def test_html_splits_oversized_paragraph_and_continues_below_its_last_fragment
    pdf = render_html(<<~HTML, "--y", "500")
      <p style="line-height: 200pt">1<br />2<br />3<br />1<br />2</p>
      <p>No.</p>
    HTML

    assert_equal 2, pdf_page_count(pdf)
    assert_includes pdf, "72 276 Td <0002> Tj"
    assert_includes pdf, "72 757.89 Td <0003> Tj"
    assert_includes pdf, "72 145.89 Td <000400050006> Tj"
  end

  def test_html_reserves_the_last_baseline_when_line_height_is_smaller_than_font_size
    pdf = render_html(<<~HTML)
      <p style="font-size: 24pt; line-height: 4pt">1<br />2</p>
      <p>3</p>
    HTML

    assert_includes pdf, "72 668 Td <0002> Tj"
    assert_includes pdf, "72 632 Td <0003> Tj"
  end

  def test_rejects_html_paragraphs_outside_the_page
    assert_html_error('<p style="width: 900pt; text-align: right">123</p>')
    assert_html_error('<p style="width: 50pt; padding: 30pt">123</p>', "--x", "500")
  end

  def test_rejects_extra_output_paths_and_conflicting_input_modes
    Dir.mktmpdir do |dir|
      output = File.join(dir, "ignored.pdf")
      assert_cli_error(output, "Expected at most one output path", "extra.pdf")
      assert_cli_error(output, "input options cannot be combined", "--text", "Wrong", "--row", "123")
      refute_path_exists output
    end
  end

  def test_html_inherited_size_and_line_height_affect_table_rows
    pdf = render_html(<<~HTML, "--width", "100")
      <div style="font-size: 24pt; line-height: 40pt; text-align: right">
        <table><tr><td>1<br />2</td></tr></table>
      </div>
    HTML

    assert_includes pdf_page_contents(pdf).first, "/F1 24 Tf"
    assert_includes pdf_page_contents(pdf).first, "72 632 100 88 re S"
    assert_includes pdf_page_contents(pdf).first, "652 Td <0002> Tj"
  end

  def test_html_colspan_draws_one_rectangle_across_two_columns
    pdf = render_html(<<~HTML, "--width", "100")
      <table>
        <tr><td style="width: 20pt">1</td><td>2</td><td>3</td></tr>
        <tr><td colspan="2">123</td><td>1</td></tr>
      </table>
    HTML

    page = pdf_page_contents(pdf).first
    assert_includes page, "72 675.2 60 22.4 re S"
    assert_includes page, "132 675.2 40 22.4 re S"
    assert_equal 5, page.scan(" re S").size
  end

  def test_html_repeats_header_background_without_coloring_other_cells
    pdf = render_html(shaded_table, "--y", "120", "--width", "100")
    first, second = pdf_page_contents(pdf)

    assert_includes first, "q 0.93333 0.93333 0.93333 rg 72 97.6 100 22.4 re f Q"
    assert_includes second, "q 0.93333 0.93333 0.93333 rg 72 747.49 100 22.4 re f Q"
    assert_equal 1, first.scan(" re f Q").size
    assert_includes second, "q 0.07059 0.20392 0.33725 rg"
  end

  def test_html_cell_padding_and_border_affect_wrapping_and_drawing
    pdf = render_html(<<~HTML, "--width", "72")
      <table><tr><td style="width: 32pt; padding: 4pt; border: 1pt solid">\u8acb\u6c42\u66f8</td>
        <td style="padding: 0; border: none">123</td></tr></table>
    HTML
    page = pdf_page_contents(pdf).first

    assert_includes page, "q 0.75 w 72.38 667.68 31.25 51.95 re S Q"
    assert_includes page, "76.75 674.45 Td <0003> Tj"
    assert_includes page, "104 708 Td <000400050006> Tj"
    assert_equal 1, page.scan(" re S").size
  end

  def test_html_cell_side_padding_affects_text_wrap_and_row_height
    pdf = render_html(<<~HTML, "--width", "32")
      <table><tr><td style="padding: 0; padding-left: 8px; padding-right: 4px;
                            padding-top: 4px; padding-bottom: 8px">\u8acb\u6c42\u66f8</td></tr></table>
      <p>1</p>
    HTML

    page = pdf_page_contents(pdf).first
    assert_includes page, "78 705 Td <0001>"
    assert_includes page, "78 676.2 Td <0003>"
    assert_includes page, "72 643.8 Td <0004>"
  end

  def test_html_block_background_stays_inside_margin_and_precedes_border_and_text
    source = '<h1 style="font-size: 12pt; width: 30pt; margin: 3pt; padding: 4pt; border: 2pt solid; ' \
             'font-weight: normal; background-color: #f00">1</h1>'
    page = pdf_page_contents(render_html(source)).first

    assert_match(/1 0 0 rg 75\.75 692\.35 39\.5 23\.9 re f Q\nq 1\.5 w .* re S Q\nBT .* 80\.5 699\.5 Td/, page)
  end

  def test_html_paints_the_background_of_each_paragraph_fragment
    pdf = render_html(<<~HTML, "--page-height", "150", "--page-margin-top", "20", "--page-margin-bottom", "50")
      <p style="margin: 0; width: 30pt; line-height: 40pt; padding: 4pt; background: #f00">1<br>2</p>
    HTML

    assert_equal [%w[0001], %w[0002]], encoded_pages(pdf)
    pdf_page_contents(pdf).each do |page|
      assert_includes page, "1 0 0 rg 72 82 38 48 re f Q"
      refute_includes page, " re S"
    end
  end

  def test_borderless_columns_align_and_clear_space_for_the_following_table
    pdf = render_html(<<~HTML, "--width", "100")
      <table><tr><td style="width: 40pt; padding: 0; border: none">\u8acb\u6c42\u66f8\u8acb\u6c42\u66f8</td>
        <td style="padding: 0; border: none">1</td></tr></table>
      <table><tr><td>2</td></tr></table>
    HTML
    page = pdf_page_contents(pdf).first

    assert_includes page, "112 708 Td <0004> Tj"
    assert_includes page, "72 693.6 Td <000100020003> Tj"
    assert_includes page, "76 675.2 Td <0005> Tj"
    assert_equal 1, page.scan(" re S").size
  end

  def test_html_cell_border_color_is_scoped_to_its_stroke
    pdf = render_html(<<~HTML, "--width", "100")
      <table><tr>
        <td style="border: 1pt solid; border-color: #ccc">1</td>
        <td>2</td>
      </tr></table>
    HTML

    page = pdf_page_contents(pdf).first
    assert_includes page, "q 0.8 0.8 0.8 RG\nq 0.75 w 72.38 696.48 49.25 23.15 re S Q\nQ\nBT"
    assert_includes page, "122 696.1 50 23.9 re S"
    assert_equal 1, page.scan(" RG").size
  end

  def test_html_cell_draws_double_top_and_solid_right_edges
    pdf = render_html(<<~HTML, "--width", "100")
      <table><tr>
        <td style="border-top: 3pt double #ccc; border-right: 2pt solid">1</td>
      </tr></table>
    HTML
    page = pdf_page_contents(pdf).first

    assert_includes page, "q 0.8 0.8 0.8 rg 72 719 100 1 re f Q"
    assert_includes page, "q 0.8 0.8 0.8 rg 72 717 100 1 re f Q"
    assert_includes page, "q 0 0 0 rg 170.5 694.6 1.5 25.4 re f Q"
    assert_includes page, "76 701 Td <0001> Tj"
  end

  def test_html_places_vertical_margins_in_pixels_without_shifting_x
    pdf = render_html('<p style="margin-top: 40px; margin-bottom: 8px">1</p><p>2</p>')

    page = pdf_page_contents(pdf).first
    assert_includes page, "72 678 Td <0001>"
    assert_includes page, "72 651.6 Td <0002>"
  end

  def test_html_reserves_vertical_margins_when_splitting_a_paragraph
    pdf = render_html(<<~HTML, "--page-height", "150", "--page-margin-top", "20", "--page-margin-bottom", "50")
      <p style="line-height: 20pt; margin-top: 40px; margin-bottom: 8px">1<br>2<br>3</p>
    HTML

    assert_equal [%w[0001 0002], %w[0003]], encoded_pages(pdf)
  end

  def test_html_draws_normal_flow_footer_once_after_body_across_pages
    pdf = render_html(<<~HTML, "--y", "130")
      <table>
        <thead><tr><th>No.</th></tr></thead>
        <tfoot style="display:table-row-group"><tr><td>3</td></tr></tfoot>
        <tbody><tr><td>1</td></tr><tr><td>2</td></tr></tbody>
      </table>
    HTML

    assert_equal [%w[000100020003 0004], %w[000100020003 0005 0006]], encoded_pages(pdf)
  end

  def test_html_draws_nonrepeating_header_only_on_first_table_page
    pdf = render_html(<<~HTML, "--y", "130", "--width", "100")
      <style>thead { display: table-row-group }</style>
      <table><thead><tr><th>No.</th></tr></thead>
        <tr><td>1</td></tr><tr><td>2</td></tr>
      </table>
    HTML

    assert_equal [%w[000100020003 0004], %w[0005]], encoded_pages(pdf)
  end

  def test_html_uses_configured_margins_for_continuation_pages
    pdf = render_html(<<~HTML, "--y", "70", "--page-margin-top", "30", "--page-margin-bottom", "20")
      <table><tr><td>1</td></tr><tr><td>2</td></tr><tr><td>3</td></tr></table><p>No.</p>
    HTML
    first, second = pdf_page_contents(pdf)

    assert_equal [%w[0001 0002], %w[0003 000400050006]], encoded_pages(pdf)
    assert_includes first, "76 54 Td"
    assert_includes second, "76 795.89 Td"
  end

  def test_rejects_page_margins_that_leave_no_content_area
    assert_cli_error("tmp/invalid-margins.pdf", "no usable height", "--page-margin-top", "842")
  end

  def test_custom_page_size_controls_page_boxes_and_pagination
    pdf = render_html("<table><tr><td>1</td></tr><tr><td>2</td></tr></table>",
                      "--page-width", "100", "--page-height", "130", "--x", "10", "--y", "45",
                      "--page-margin-top", "20", "--page-margin-bottom", "10")
    assert_equal [%w[0001], %w[0002]], encoded_pages(pdf)
    assert_equal 2, pdf.scan("/MediaBox [0 0 100 130]").size
    assert_includes pdf_page_contents(pdf).last, "14 94 Td"
  end

  def test_small_page_defaults_keep_html_on_the_page
    pdf = render_html("<p>1</p>", "--page-width", "100", "--page-height", "130",
                      "--page-margin-top", "10", "--page-margin-bottom", "10")

    assert_includes pdf_page_contents(pdf).first, "72 96 Td"
  end

  def test_html_draws_cell_headings_and_inline_text_on_separate_lines
    pdf = render_html(<<~HTML)
      <table><tr><td><h4 class="heading">1</h4><strong>2</strong><br><small><em>3</em></small></td></tr></table>
    HTML

    page = pdf_page_contents(pdf).first
    assert_includes page, "76 704 Td <0001>"
    assert_includes page, "76 689.6 Td <0002>"
    assert_includes page, "76 675.2 Td <0003>"
  end

  def test_html_wraps_cell_text_around_a_nowrap_span
    pdf = render_html(<<~HTML, "--width", "20")
      <table><tr><td>1<span style="white-space: nowrap"><span>2</span>3</span>1</td></tr></table>
    HTML

    assert_equal [%w[0001 00020003 0001]], encoded_pages(pdf)
  end

  def test_html_resolves_percentage_columns_against_the_table_width
    pdf = render_html(<<~HTML, "--width", "200")
      <table width="100%" style="width: 100pt">
        <tr><td width="20%">1</td><td width="50%" style="width: 30pt">2</td><td>3</td></tr>
      </table>
    HTML

    page = pdf_page_contents(pdf).first
    assert_includes page, "76 704 Td <0001>"
    assert_includes page, "96 704 Td <0002>"
    assert_includes page, "126 704 Td <0003>"
  end

  def test_html_default_position_matches_the_ruby_api_with_a_large_top_margin
    source = "<p>1</p>"
    pdf = render_html(source, "--page-margin-top", "200")

    assert_includes pdf_page_contents(pdf).first, "72 617.89 Td"
    assert_equal Kumihan.render(source, font_path: japanese_font, page_margin_top: 200), pdf
  end

  private

  def shaded_table
    <<~HTML
      <style>th { background-color: #eee } td { background-color: #123456 }</style>
      <table>
        <thead><tr><th>No.</th></tr></thead>
        <tr><td style="background-color: transparent">1</td></tr>
        <tr><td>2</td></tr>
      </table>
    HTML
  end

  def encoded_pages(pdf)
    pdf_page_contents(pdf).map { |page| page.scan(/<([0-9A-F]+)> Tj/).flatten }
  end

  def assert_cli_error(output, message, *options)
    result = run_cli(output, *options)
    assert_equal 1, result[:status]
    assert_includes result[:stderr], message
  end

  def assert_html_error(source, *options)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "report.html")
      output = File.join(dir, "report.pdf")
      File.write(input, source)
      assert_cli_error(output, "exceeds the page width", "--font", japanese_font, "--html", input, *options)
      refute_path_exists output
    end
  end

  def render_html(source, *options)
    Dir.mktmpdir do |dir|
      input = File.join(dir, "report.html")
      output = File.join(dir, "report.pdf")
      File.write(input, source)
      result = run_cli(output, "--font", japanese_font, "--html", input, *options)
      assert_equal 0, result[:status], result[:stderr]
      File.binread(output)
    end
  end

  def stylesheet_report
    <<~HTML
      <style>
        .amount { font-size: 24pt; text-align: center }
        p { font-size: 12pt; line-height: 40pt }
      </style>
      <p class="amount" style="text-align: right">\u8acb\u6c42<br />\u66f8</p>
    HTML
  end

  def aligned_table
    <<~HTML
      <table>
        <thead><tr><th style="text-align: center">\u66f8</th></tr></thead>
        <tr><td style="text-align: right">\u8acb\u6c42\u66f8</td></tr>
      </table>
    HTML
  end

  def styled_report
    <<~HTML
      <p style="width: 24pt; margin: 3pt; padding: 4pt; border: 2pt solid">\u8acb\u6c42\u66f8</p>
      <table><tr><td style="width: 32pt">No.</td><td>123</td></tr></table>
    HTML
  end

  def japanese_font
    fixture_path("fonts", "zen-kaku-gothic-new-subset.ttf")
  end

  def run_cli(*arguments)
    stdout = StringIO.new
    stderr = StringIO.new
    status = Kumihan::CLI.new(stdout:, stderr:).run(arguments)

    { status:, stdout: stdout.string, stderr: stderr.string }
  end

  def debug_shape_commands
    [
      "0.9 0.95 1 rg",
      "68 710 240 28 re f",
      "2 w",
      "0.1 0.3 0.8 RG",
      "72 700 m 300 700 l S",
      "72 620 200 50 re S"
    ]
  end
end
