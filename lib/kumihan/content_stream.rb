# frozen_string_literal: true

module Kumihan
  # Stores PDF page drawing commands before they are wrapped as a stream object.
  class ContentStream
    TextRun = Data.define(:command, :floating) do
      def to_s
        command
      end
    end

    # Move only normal runs through the last float, keeping each run's graphics state intact.
    def order_floats(start)
      last = @commands.rindex { |item| item.is_a?(TextRun) && item.floating }
      return unless last && last >= start

      normal, earlier = @commands[start..last].partition { |item| item.is_a?(TextRun) && !item.floating }
      @commands[start..last] = earlier + normal
    end

    def command_count
      @commands.size
    end

    # Fragment height is only known after its children have been drawn.
    def insert_before(index)
      return if index == command_count

      start = command_count
      yield
      @commands.insert(index, *@commands.slice!(start..))
    end

    def initialize
      @commands = []
    end

    def text(value, x:, y:, size: 12)
      draw_text("(#{escape_text(value)})", x:, y:, size:, font: "F1")
    end

    def encoded_text(hex, x:, y:, size:, **style)
      start = command_count
      paint_encoded_text(hex, x:, y:, size:, **style)
      if style[:underline]
        fill_rect(x:, y: y - (size / 6.0), width: style[:underline], height: size / 16.0, color: style[:color])
      end
      return if style[:floating].nil?

      @commands << TextRun.new(@commands.slice!(start..).join("\n"), style[:floating])
    end

    def paint_encoded_text(hex, x:, y:, size:, **style)
      font = style.fetch(:font, "F1")
      color = style[:color]
      synthetic = style[:synthetic]
      spacing = style.fetch(:spacing, 0)
      styled = color || synthetic || !spacing.zero?
      begin_text_style(color, synthetic, size) if styled
      draw_text("<#{hex}>", x:, y:, size:, font:, mode: text_mode(spacing, synthetic))
      @commands << "Q" if styled
    end
    private :paint_encoded_text

    def image(name, x:, y:, width:, height:)
      matrix = [width, 0, 0, height, x, y].map { |value| format_number(value) }.join(" ")
      @commands << "q #{matrix} cm /#{name} Do Q"
    end

    def line(x1:, y1:, x2:, y2:)
      @commands << [
        "#{format_number(x1)} #{format_number(y1)} m",
        "#{format_number(x2)} #{format_number(y2)} l",
        "S"
      ].join(" ")
    end

    def rect(x:, y:, width:, height:, stroke_width: nil)
      command = [
        "#{format_number(x)} #{format_number(y)}",
        "#{format_number(width)} #{format_number(height)} re",
        "S"
      ].join(" ")
      @commands << (stroke_width ? "q #{format_number(stroke_width)} w #{command} Q" : command)
    end

    def fill_rect(x:, y:, width:, height:, color: nil)
      command = [
        "#{format_number(x)} #{format_number(y)}",
        "#{format_number(width)} #{format_number(height)} re",
        "f"
      ].join(" ")
      @commands << (color ? "q #{rgb_components(color)} rg #{command} Q" : command)
    end

    def line_width(width)
      @commands << "#{format_number(width)} w"
    end

    def with_stroke_color(color)
      @commands << "q #{rgb_components(color)} RG"
      yield
    ensure
      @commands << "Q"
    end

    def stroke_color(red:, green:, blue:)
      @commands << [
        format_number(red),
        format_number(green),
        format_number(blue),
        "RG"
      ].join(" ")
    end

    def fill_color(red:, green:, blue:)
      @commands << [
        format_number(red),
        format_number(green),
        format_number(blue),
        "rg"
      ].join(" ")
    end

    def to_pdf_object
      stream = @commands.join("\n")

      "<< /Length #{stream.bytesize} >>\nstream\n#{stream}\nendstream"
    end

    private

    def text_mode(spacing, synthetic)
      mode = synthetic ? "2 Tr " : ""
      spacing.zero? ? mode : "#{mode}#{format_number(spacing)} Tc "
    end

    def begin_text_style(color, synthetic, size)
      @commands << "q"
      @commands << "#{rgb_components(color)} rg" if color
      @commands << "#{rgb_components(color || [0, 0, 0])} RG #{format_number(size * 0.03)} w" if synthetic
    end

    def rgb_components(color)
      color.map { |component| format("%.5f", component).sub(/\.?0+\z/, "") }.join(" ")
    end

    def draw_text(operand, x:, y:, size:, **options)
      font = options.fetch(:font)
      mode = options[:mode]
      @commands << "BT #{mode}/#{font} #{format_number(size)} Tf " \
                   "#{format_number(x)} #{format_number(y)} Td #{operand} Tj ET"
    end

    def escape_text(value)
      value.to_s.gsub(/[\\()]/) { |character| "\\#{character}" }
    end

    def format_number(value)
      return value.to_s if value.is_a?(Integer)

      format("%.2f", value).sub(/\.?0+\z/, "")
    end
  end
end
