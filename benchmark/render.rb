# frozen_string_literal: true

require "json"
require_relative "../lib/kumihan"

# Match the supported parts of the browser reference wrapper. Table layout
# is already fixed with no cell spacing; specify the border inside each cell.
RESET = <<~CSS
  p, h1, h2 { margin: 0 }
  h1 { font-size: 24pt }
  h2 { font-size: 18pt }
  table { width: 100% }
  td, th { padding: 4pt; border: 1pt solid #000 }
CSS

font, directory = ARGV
errors = {}
JSON.parse($stdin.read).each do |name, html|
  pdf = Kumihan.render(html, font_path: font, css: RESET, x: 36, y: 805.89, width: 523.28,
                             page_margin_top: 36, page_margin_bottom: 36)
  File.binwrite(File.join(directory, "#{name}.pdf"), pdf)
rescue Kumihan::Error => e
  errors[name] = e.message
end
puts JSON.generate(errors)
