# frozen_string_literal: true

require "fileutils"
require "optparse"
require_relative "html/renderer"

module Kumihan
  # Command-line entry point for generating inspectable Kumihan output files.
  class CLI
    DEFAULT_OUTPUT = "tmp/kumihan-output.pdf"
    DEFAULT_TEXT = "Hello Kumihan"

    def initialize(stdout: $stdout, stderr: $stderr)
      @stdout = stdout
      @stderr = stderr
    end

    def run(arguments)
      return write_help if help_arguments?(arguments)

      write_pdf(arguments)
    rescue OptionParser::ParseError => e
      @stderr.puts e.message
      @stderr.puts help
      1
    rescue Error => e
      @stderr.puts e.message
      1
    end

    private

    def help_arguments?(arguments)
      arguments in ["--help" | "-h"]
    end

    def write_help
      @stdout.puts help
      0
    end

    def write_pdf(arguments)
      options = parse_pdf_options(arguments)
      path = options.fetch(:output)
      write_output(path, sample_pdf(options))
      @stdout.puts "Wrote #{path}"
      0
    end

    def write_output(path, pdf)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, pdf)
    rescue SystemCallError, IOError => e
      raise Error, "Cannot write PDF output: #{e.message}"
    end

    def parse_pdf_options(arguments)
      options = default_pdf_options
      paths = pdf_option_parser(options).parse(arguments)
      raise Error, "Expected at most one output path" if paths.length > 1

      options[:output] = paths.first || DEFAULT_OUTPUT
      validate_input_mode(options)
      options
    end

    def validate_input_mode(options)
      validate_html_options(options)
      modes = [options.key?(:html), table_input?(options), options.key?(:text) || !options[:blocks].empty?]
      raise Error, "HTML, table, and text input options cannot be combined" if modes.count(true) > 1
    end

    def validate_html_options(options)
      return if options[:html]

      %i[zoom fit_to_width css asset_root unsupported_css html_defaults].each do |key|
        raise Error, "--#{key.to_s.tr("_", "-")} requires --html" if options.key?(key)
      end
    end

    def table_input?(options)
      %i[columns rows header].any? { |key| options.key?(key) }
    end

    def default_pdf_options
      {
        blocks: [],
        debug_shapes: false,
        second_page: nil
      }
    end

    def pdf_option_parser(options)
      OptionParser.new do |opts|
        opts.banner = "Usage: kumihan [OUTPUT] [options]"
        define_text_options(opts, options)
        define_text_box_options(opts, options)
        define_block_options(opts, options)
        define_table_options(opts, options)
        define_auxiliary_options(opts, options)
        define_page_options(opts, options)
        define_html_options(opts, options)
      end
    end

    def define_html_options(opts, options)
      define_html_modes(opts, options)
      opts.on("--asset-root DIR") { |path| options[:asset_root] = path }
      opts.on("--css PATH") { |path| options[:css] = path }
      opts.on("--zoom FACTOR", Float) { |value| options[:zoom] = value }
      opts.on("--fit-to-width") { options[:fit_to_width] = true }
      opts.on("--html PATH") { |path| options[:html] = path }
    end

    def define_html_modes(opts, options)
      opts.on("--html-defaults MODE", %w[report browser]) { |mode| options[:html_defaults] = mode.to_sym }
      opts.on("--unsupported-css MODE", Css::Policy::MODES.map(&:to_s)) { |mode| options[:unsupported_css] = mode.to_sym }
    end

    def define_page_options(opts, options)
      opts.on("--page-width LENGTH") { |value| options[:page_width] = value }
      opts.on("--page-height LENGTH") { |value| options[:page_height] = value }
      opts.on("--page-margin-top LENGTH") { |value| options[:page_margin_top] = value }
      opts.on("--page-margin-bottom LENGTH") { |value| options[:page_margin_bottom] = value }
    end

    def define_table_options(opts, options)
      opts.on("--columns WIDTHS") { |widths| options[:columns] = widths.split(",", -1) }
      opts.on("--row CELLS") { |row| (options[:rows] ||= []) << table_cells(row) }
      opts.on("--header CELLS") { |header| options[:header] = table_cells(header) }
    end

    def table_cells(value)
      value.empty? ? [""] : value.split("|", -1)
    end

    def define_block_options(opts, options)
      %i[margin padding border].each do |key|
        opts.on("--#{key} POINTS", Float) { |points| options[key] = points }
      end
    end

    def define_text_box_options(opts, options)
      opts.on("--width POINTS", Float) { |width| options[:width] = width }
      opts.on("--line-height POINTS", Float) { |height| options[:line_height] = height }
      opts.on("--align ALIGNMENT", %w[left center right]) { |align| options[:align] = align }
      opts.on("--block TEXT") { |text| options[:blocks] << text }
    end

    def define_text_options(opts, options)
      opts.on("--text TEXT", "Text to draw in the PDF") { |text| options[:text] = text }
      opts.on("--font PATH", "Embed a font") { |path| options[:font_path] = path }
      opts.on("--x POINTS", Float, "Text x position in pt") { |x| options[:x] = x }
      opts.on("--y POINTS", Float, "Text y position in pt") { |y| options[:y] = y }
      opts.on("--size POINTS", Float, "Font size in pt") { |size| options[:size] = size }
      opts.on("--second-page TEXT", "Add a second page with text") { |text| options[:second_page] = text }
    end

    def define_auxiliary_options(opts, options)
      opts.on("--debug-shapes", "Draw sample line and rectangle") { options[:debug_shapes] = true }
      define_font_variants(opts, options)
    end

    def define_font_variants(opts, options)
      define_font_indices(opts, options)
      opts.on("--no-subset") { options[:subset] = false }
      opts.on("--bold-font PATH", "TrueType font for HTML strong text") { |path| options[:bold_font_path] = path }
      opts.on("--italic-font PATH", "TrueType font for HTML em text") { |path| options[:italic_font_path] = path }
    end

    def define_font_indices(opts, options)
      { regular: "font", bold: "bold-font", italic: "italic-font" }.each do |face, name|
        opts.on("--#{name}-index N", Integer) do |index|
          options[:font_indices] ||= {}
          options[:font_indices][face] = index
        end
      end
    end

    def sample_pdf(options)
      writer = build_writer(options)
      draw_debug_shapes(writer) if options[:debug_shapes]
      draw_first_page(writer, options)
      write_second_page(writer, options) if options[:second_page]

      writer.render
    end

    def build_writer(options)
      page_options = options.slice(:font_path, :page_width, :page_height, :page_margin_top, :page_margin_bottom,
                                   *Writer::FONT_OPTIONS)
      Kumihan::Writer.new(**page_options)
    end

    def draw_first_page(writer, options)
      return draw_html(writer, options) if options[:html]

      columns = options[:columns]
      rows = options[:rows]
      unless table_input?(options)
        return draw_text(writer, [options.fetch(:text, DEFAULT_TEXT), *options[:blocks]], options)
      end

      raise Error, "Table output requires --columns and at least one --row" unless columns && rows

      writer.table(rows, columns:, **position_options(writer, options), **options.slice(:header))
    end

    def draw_html(writer, options)
      source = read_source(options.fetch(:html), "HTML")
      settings = options.slice(:width, :x, :y, :size, :asset_root, :unsupported_css,
                               :zoom, :html_defaults, :fit_to_width)
      settings[:css] = read_source(options[:css], "CSS") if options[:css]
      Html::Renderer.draw_source(source, writer:, **settings, on_warning: ->(warning) { @stderr.puts warning.message })
    end

    def read_source(path, label)
      File.read(path, encoding: "UTF-8")
    rescue SystemCallError => e
      raise Error, "Cannot read #{label} input: #{e.message}"
    end

    def write_second_page(writer, options)
      writer.new_page
      draw_text(writer, [options[:second_page]], options)
    end

    def draw_text(writer, paragraphs, options)
      position = position_options(writer, options)
      style = options.slice(:width, :line_height, :align, :margin, :padding, :border)
      return writer.text(paragraphs.first, **position) if style.empty? && paragraphs.one?

      raise Error, "Text box and block options require --width" unless style.key?(:width)

      writer.text_blocks(paragraphs, **position, **style)
    end

    def position_options(writer, options)
      top = options.key?(:page_height) ? [720, writer.content_top].min : 720
      { x: 72, y: top, size: 12 }.merge(options.slice(:x, :y, :size))
    end

    def draw_debug_shapes(writer)
      writer.fill_color(red: 0.9, green: 0.95, blue: 1)
      writer.fill_rect(x: 68, y: 710, width: 240, height: 28)
      writer.line_width(2)
      writer.stroke_color(red: 0.1, green: 0.3, blue: 0.8)
      writer.line(x1: 72, y1: 700, x2: 300, y2: 700)
      writer.rect(x: 72, y: 620, width: 200, height: 50)
    end

    def help
      <<~HELP
        Usage:
          kumihan [OUTPUT] [options]

        Options:
          -h, --help      Show this help.
          --text TEXT     Text to draw. Default: #{DEFAULT_TEXT}
          --unsupported-css MODE  Handle unsupported CSS: raise, warn or ignore.
          --asset-root DIR  Resolve HTML image paths under this directory.
          --css PATH      Read a UTF-8 stylesheet before embedded HTML styles.
          --zoom FACTOR   Scale HTML content before layout (default: 1).
          --fit-to-width  Shrink HTML to fit, down to half the requested zoom.
          --html-defaults MODE
                          Use report (default) or browser text and body defaults.
          --html PATH     Read an XML-compatible HTML fragment (requires --font).
          --font PATH     Embed a standalone TrueType font or a collection face.
          --font-index N, --bold-font-index N, --italic-font-index N
                          Select a CID CFF1 collection face (zero-based; requires --no-subset).
          --no-subset     Embed full fonts instead of used glyphs only.
          --bold-font PATH, --italic-font PATH
                          Optional TrueType faces for HTML strong and em text.
          --x POINTS      Text x position in pt. Default: 72
          --y POINTS      Initial y position in pt. Default: 720 or lower to fit an HTML page.
          --page-width LENGTH, --page-height LENGTH
                          Paper size and margins accept pt (default), px, mm, cm or in. Default: A4
          --page-margin-top LENGTH
                          Top margin for continuation pages and the default HTML position. Default: 72
          --page-margin-bottom LENGTH
                          Bottom margin for automatic pagination. Default: 72
          --size POINTS   Font size in pt. Default: 12
          --width POINTS  Wrap text to this width in pt (requires --font).
          --block TEXT    Append a paragraph on the first page (requires --width; repeatable).
          --columns WIDTHS
                          Draw a table using comma-separated column widths in pt (requires --font).
          --row CELLS     Add a table row with cells separated by | (repeatable).
          --header CELLS  Repeat this table header on each page; separate cells with |.
          --margin POINTS, --padding POINTS, --border POINTS
                          Apply the same spacing or border width on all sides (requires --width).
          --line-height POINTS
                          Baseline spacing in pt (requires --width).
          --align ALIGNMENT
                          left, center, or right (requires --width).
          --debug-shapes  Draw sample line and rectangle.
          --second-page TEXT
                          Add a second page with text.
      HELP
    end
  end
end
