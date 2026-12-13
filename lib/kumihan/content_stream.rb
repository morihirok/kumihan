# frozen_string_literal: true

module Kumihan
  # Stores PDF page drawing commands before they are wrapped as a stream object.
  class ContentStream
    def initialize
      @commands = []
    end

    def text(value, x:, y:, size: 12)
      draw_text("(#{escape_text(value)})", x:, y:, size:, font: "F1")
    end

    def encoded_text(hex, x:, y:, size:, font: "F1")
      draw_text("<#{hex}>", x:, y:, size:, font:)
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

    def rgb_components(color)
      color.map { |component| format("%.5f", component).sub(/\.?0+\z/, "") }.join(" ")
    end

    def draw_text(operand, x:, y:, size:, font:)
      @commands << "BT /#{font} #{format_number(size)} Tf #{format_number(x)} #{format_number(y)} Td #{operand} Tj ET"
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
