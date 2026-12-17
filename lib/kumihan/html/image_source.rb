# frozen_string_literal: true

require_relative "../raster_image"

module Kumihan
  module Html
    # Resolves image keys without granting HTML implicit file or network access.
    class ImageSource
      MAX_BYTES = 10 * 1024 * 1024
      MAX_BASE64 = ((MAX_BYTES + 2) / 3) * 4

      def initialize(images: {}, image_resolver: nil, asset_root: nil)
        @images = images
        @resolver = image_resolver
        @root = directory(asset_root) if asset_root
      end

      def fetch(source)
        bytes = @images.fetch(source) { resolve(source) }
        raise Error, "Expected image bytes" unless bytes.is_a?(String)
        raise Error, "Image exceeds 10 MiB" if bytes.bytesize > MAX_BYTES

        bytes
      end

      private

      def resolve(source)
        return decode(source) if source.match?(/\Adata:/i)

        bytes = @resolver&.call(source)
        return bytes unless bytes.nil?
        raise Error, "No image supplied for this source" unless @root

        local_image(source)
      end

      def decode(source)
        header = %r{\Adata:image/(png|jpeg);base64,}i.match(source)
        raise Error, "Expected a Base64 PNG or JPEG data URI" unless header
        raise Error, "Image exceeds 10 MiB" if source.bytesize - header.end(0) > MAX_BASE64

        bytes = source.byteslice(header.end(0)..).unpack1("m0")
        signature = header[1].casecmp?("png") ? RasterImage::PNG : "\xff\xd8".b
        raise Error, "Image data does not match its media type" unless bytes.start_with?(signature)

        bytes
      rescue ArgumentError
        raise Error, "Invalid Base64 image data"
      end

      def directory(root)
        path = File.realpath(root)
        raise Error, "Expected an asset directory" unless File.directory?(path)

        path
      rescue SystemCallError, ArgumentError, TypeError
        raise Error, "Invalid asset root"
      end

      def local_image(source)
        path = local_path(source)
        raise Error, "Expected a regular image file" unless File.file?(path)

        File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
          raise Error, "Expected a regular image file" unless file.stat.file?

          file.binmode.read(MAX_BYTES + 1)
        end
      rescue SystemCallError, ArgumentError, IOError
        raise Error, "Cannot read image under asset root"
      end

      def local_path(source)
        if source.start_with?("//") || source.match?(/[:\\\x00]/) || source.split("/").include?("..")
          raise Error, "Expected a local path under asset root"
        end

        path = File.realpath(File.join(@root, source.delete_prefix("/")))
        raise Error, "Image outside asset root" unless path.start_with?(File.join(@root, ""))

        path
      end
    end
  end
end
