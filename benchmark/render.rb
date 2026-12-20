# frozen_string_literal: true

require "json"
require_relative "../lib/kumihan"

font, directory = ARGV
errors = {}
JSON.parse($stdin.read).each do |name, html|
  pdf = Kumihan.render(html, font_path: font, x: 36, y: 805.89, width: 523.28,
                             page_margin_top: 36, page_margin_bottom: 36)
  File.binwrite(File.join(directory, "#{name}.pdf"), pdf)
rescue Kumihan::Error => e
  errors[name] = e.message
end
puts JSON.generate(errors)
