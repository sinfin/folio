# frozen_string_literal: true

# Stores generated thumbnails and their WebP variants, honoring
# the optional `thumbnail_store_options` of the image record.
#
# `thumbnail_store_options` may return:
# - `path_base` - stores files under "<path_base>/<size>/<name>"
# - `private` - marks the stored thumbnail as private (signed URLs); it is
#   recorded in thumbnail data and never passed to the datastore
# - any other key (e.g. `headers`) - passed to the Dragonfly datastore `write`
class Folio::Thumbnails::Storage
  GRAVITIES = {
    "east" => "e",
    "north" => "n",
    "south" => "s",
    "west" => "w",
  }.freeze

  # Crop gravity appended to cropped ("#") sizes when generating thumbnails
  def self.default_gravity(image:, size:)
    return unless size.end_with?("#")

    GRAVITIES.fetch(image.try(:default_gravity), "c")
  end

  # `size` is the thumbnail_sizes key (e.g. "100x100#"), `gravity` the crop
  # gravity appended to it when generating ("c", "n", ...). Thumbnail data
  # stored without gravity falls back to the image's current default gravity.
  def initialize(image:, size:, gravity: nil)
    @image = image
    @size = "#{size}#{gravity || self.class.default_gravity(image:, size:)}"
  end

  def store(content)
    content.store(datastore_options(name: content.name))
  end

  def store_webp(thumbnail)
    webp = thumbnail.convert_to_webp
    webp.name = Pathname(webp.name || "webp").sub_ext(".webp").to_s
    webp_uid = store(webp)

    {
      webp_uid:,
      webp_url: Folio::S3.url_rewrite(Dragonfly.app.datastore.url_for(webp_uid)),
      webp_signature: webp.signature,
    }
  end

  def private?
    !!thumbnail_store_options[:private]
  end

  private
    attr_reader :image, :size

    def datastore_options(name:)
      options = thumbnail_store_options.except(:path_base, :private)
      path_base = thumbnail_store_options[:path_base]
      return options if path_base.blank?

      options.merge(path: "#{path_base}/#{size_for_path}/#{name}")
    end

    def size_for_path
      size.tr("#", "H")
          .gsub(">", "GT")
          .gsub("<", "LT")
          .gsub(/\W/, "")
    end

    def thumbnail_store_options
      @thumbnail_store_options ||= (image.try(:thumbnail_store_options) || {}).to_h.symbolize_keys
    end
end
