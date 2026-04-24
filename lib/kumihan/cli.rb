# frozen_string_literal: true

require "fileutils"
require "optparse"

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
      options = default_pdf_options
      pdf_option_parser(options).parse!(arguments)
      options[:output] = arguments.shift || options[:output]

      write_sample_pdf(options)
      @stdout.puts "Wrote #{options[:output]}"
      0
    end

    def default_pdf_options
      {
        output: DEFAULT_OUTPUT,
        text: DEFAULT_TEXT,
        x: 72,
        y: 720,
        size: 12
      }
    end

    def pdf_option_parser(options)
      OptionParser.new do |opts|
        opts.banner = "Usage: kumihan [OUTPUT] [options]"
        opts.on("--text TEXT", "Text to draw in the PDF") { |text| options[:text] = text }
        opts.on("--x POINTS", Float, "Text x position in pt") { |x| options[:x] = x }
        opts.on("--y POINTS", Float, "Text y position in pt") { |y| options[:y] = y }
        opts.on("--size POINTS", Float, "Font size in pt") { |size| options[:size] = size }
      end
    end

    def write_sample_pdf(options)
      writer = Kumihan::Pdf::Writer.new
      writer.text(options[:text], x: options[:x], y: options[:y], size: options[:size])

      FileUtils.mkdir_p(File.dirname(options[:output]))
      File.binwrite(options[:output], writer.render)
    end

    def help
      <<~HELP
        Usage:
          kumihan [OUTPUT] [options]

        Options:
          -h, --help      Show this help.
          --text TEXT     Text to draw. Default: #{DEFAULT_TEXT}
          --x POINTS      Text x position in pt. Default: 72
          --y POINTS      Text y position in pt. Default: 720
          --size POINTS   Font size in pt. Default: 12
      HELP
    end
  end
end
