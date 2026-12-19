# frozen_string_literal: true

require "zlib"
require "stringio"

module Kumihan
  # PDF image XObjects for caller-supplied logo bytes.
  class RasterImage
    PNG = "\x89PNG\r\n\x1a\n".b.freeze
    MAX_PIXELS = 4_000_000
    attr_reader :width, :height

    def initialize(bytes)
      raise Error, "Expected image bytes" unless bytes.is_a?(String)

      load_data(bytes.b)
    rescue Zlib::Error, EOFError, ArgumentError => e
      raise Error, "Invalid image: #{e.message}"
    end

    def scaled_size(width, height, zoom: 1, max_width: nil, max_height: nil)
      width ||= height ? height * @width / @height : @width * 0.75
      height ||= width * @height / @width
      scale = [zoom, max_width&.fdiv(width), max_height&.fdiv(height)].compact.min
      [[width * scale, max_width].compact.min, [height * scale, max_height].compact.min]
    end

    def load_data(data)
      if data.start_with?(PNG)
        read_png(StringIO.new(data, "rb").tap { |input| input.pos = PNG.size })
      elsif data.start_with?("\xff\xd8".b) && data.end_with?("\xff\xd9".b)
        read_jpeg(data)
      else
        raise Error, "Expected PNG or JPEG data"
      end
    end
    private :load_data

    def add_to(store)
      mask = store.add(object(@alpha, 1)) if @alpha
      store.add(object(@data, @channels, mask:))
    end

    private

    def object(data, channels, mask: nil)
      space = channels == 1 ? "DeviceGray" : "DeviceRGB"
      options = @jpeg ? "/Filter /DCTDecode" : png_filter(channels)
      options += " /SMask #{mask.reference}" if mask
      "<< /Type /XObject /Subtype /Image /Width #{@width} /Height #{@height} " \
      "/ColorSpace /#{space} /BitsPerComponent 8 #{options} /Length #{data.bytesize} >>\nstream\n#{data}\nendstream".b
    end

    def png_filter(channels)
      "/Filter /FlateDecode /DecodeParms << /Predictor 15 /Colors #{channels} /Columns #{@width} >>"
    end

    def read_bytes(input, length)
      raise Error, "Truncated image" if length.negative? || length > input.size - input.pos

      input.read(length)
    end

    def dimensions(width, height)
      unless width.positive? && height.positive? && width * height <= MAX_PIXELS
        raise Error, "Invalid image dimensions or image exceeds pixel limit"
      end

      @width = width
      @height = height
    end

    def read_jpeg(data)
      input = StringIO.new(data, "rb")
      input.pos = 2
      loop do
        raise Error, "Invalid JPEG marker" unless input.readbyte == 255

        marker = input.readbyte
        marker = input.readbyte while marker == 255
        segment = read_bytes(input, read_bytes(input, 2).unpack1("n") - 2)
        return jpeg_frame(data, segment) if [192, 194].include?(marker)
      end
    end

    def jpeg_frame(data, frame)
      depth, height, width, channels = frame.unpack("CnnC")
      valid = depth == 8 && [1, 3].include?(channels) && frame.size == 6 + (3 * channels)
      raise Error, "Unsupported JPEG frame" unless valid

      dimensions(width, height)
      @channels = channels
      @jpeg = true
      @data = data
    end

    def png_chunk(input)
      length, type = read_bytes(input, 8).unpack("Na4")
      bytes = read_bytes(input, length)
      raise Error, "Invalid PNG checksum" unless read_bytes(input, 4).unpack1("N") == Zlib.crc32(type + bytes)

      [type, bytes]
    end

    def read_png(input)
      type, header = png_chunk(input)
      raise Error, "Invalid PNG header" unless type == "IHDR" && header.size == 13

      width, height, depth, color, flags = header.unpack("NNCCa3")
      dimensions(width, height)
      raise Error, "Expected noninterlaced 8-bit grayscale or RGB PNG" unless supported_png?(depth, color, flags)

      @channels = color.anybits?(2) ? 3 : 1
      png_pixels(input, color.anybits?(4))
    end

    def supported_png?(depth, color, flags)
      depth == 8 && [0, 2, 4, 6].include?(color) && flags.bytes.all?(&:zero?)
    end

    def png_pixels(input, alpha)
      compressed = +"".b
      loop do
        type, bytes = png_chunk(input)
        break if type == "IEND"
        raise Error, "Unsupported PNG transparency" if type == "tRNS"

        compressed << bytes if type == "IDAT"
      end
      stride = 1 + (@width * (@channels + (alpha ? 1 : 0)))
      rows = inflate_rows(compressed, stride)
      @data = alpha ? split_alpha(rows, stride) : compressed
    end

    def inflate_rows(data, stride)
      rows = +"".b
      Zlib::Inflate.inflate(data) do |chunk|
        rows << chunk
        raise Error, "Invalid PNG size" if rows.size > stride * @height
      end
      raise Error, "Invalid PNG size" unless rows.size == stride * @height
      raise Error, "Invalid PNG predictor" if @height.times.any? { |i| rows.getbyte(i * stride) > 4 }

      rows
    end

    # PNG predictors operate independently per channel, including alpha.
    def split_alpha(rows, stride)
      colors = +"".b
      alpha = +"".b
      @height.times do |row|
        offset = row * stride
        colors << rows.getbyte(offset)
        alpha << rows.getbyte(offset)
        copy_pixels(rows, offset + 1, colors, alpha)
      end
      @alpha = Zlib::Deflate.deflate(alpha)
      Zlib::Deflate.deflate(colors)
    end

    def copy_pixels(rows, offset, colors, alpha)
      @width.times do
        colors << rows.byteslice(offset, @channels)
        alpha << rows.getbyte(offset + @channels)
        offset += @channels + 1
      end
    end
  end
end
