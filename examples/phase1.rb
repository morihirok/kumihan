# frozen_string_literal: true

require "fileutils"
require_relative "../lib/kumihan"

output = ARGV.fetch(0, "tmp/phase1.pdf")

writer = Kumihan::Writer.new
writer.fill_color(red: 0.9, green: 0.95, blue: 1)
writer.fill_rect(x: 68, y: 710, width: 260, height: 30)
writer.line_width(2)
writer.stroke_color(red: 0.1, green: 0.3, blue: 0.8)
writer.line(x1: 72, y1: 700, x2: 320, y2: 700)
writer.rect(x: 72, y: 620, width: 220, height: 50)
writer.text("Kumihan Phase 1", x: 72, y: 720, size: 14)
writer.text("text / line / rectangle", x: 84, y: 646, size: 12)

writer.new_page
writer.stroke_color(red: 0.2, green: 0.2, blue: 0.2)
writer.line_width(1)
writer.rect(x: 72, y: 650, width: 260, height: 90)
writer.text("Second page", x: 96, y: 710, size: 14)
writer.text("minimal multi-page output", x: 96, y: 688, size: 12)

FileUtils.mkdir_p(File.dirname(output))
File.binwrite(output, writer.render)
puts "Wrote #{output}"
