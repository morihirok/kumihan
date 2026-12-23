# frozen_string_literal: true

require "json"
require_relative "../lib/kumihan"

font, directory = ARGV
errors = {}
JSON.parse($stdin.read).each do |name, item|
  margin = item.fetch("margin") * 72 / 25.4
  width = item.fetch("mm") * 72 / 25.4
  pdf = Kumihan.render(item.fetch("html"), font_path: font, html_defaults: :browser, unsupported_css: :raise,
                                           page_width: width, x: margin, width: width - (2 * margin),
                                           page_margin_top: margin, page_margin_bottom: margin)
  File.binwrite(File.join(directory, "#{name}.pdf"), pdf)
rescue Kumihan::Error => e
  errors[name] = e.message
end
puts JSON.generate(errors)
