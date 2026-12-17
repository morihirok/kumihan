# frozen_string_literal: true

require_relative "kumihan/version"
require_relative "kumihan/cli"
require_relative "kumihan/font/true_type_file"
require_relative "kumihan/font/metrics"
require_relative "kumihan/object_store"
require_relative "kumihan/page"
require_relative "kumihan/writer"

# Public entry points for report PDF generation.
module Kumihan
  class Error < StandardError; end

  PAGE_OPTIONS = %i[missing_glyph page_width page_height page_margin_top page_margin_bottom bold_font_path
                    italic_font_path].freeze
  private_constant :PAGE_OPTIONS

  # Renders generated HTML to PDF bytes without writing a file.
  def self.render(html, font_path:, **options)
    writer = Writer.new(font_path:, **options.slice(*PAGE_OPTIONS))
    Html::Renderer.draw_source(html, writer:, **options.except(*PAGE_OPTIONS))
    writer.render
  end
end
