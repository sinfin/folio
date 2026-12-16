# frozen_string_literal: true

module Folio::Console::Api::ImagesControllerAdditions
  extend ActiveSupport::Concern

  # Same tolerance as the crop groups of the newer console (retina sizes are rounded).
  CROP_RATIO_TOLERANCE = 0.02
  CROP_KEY_PATTERN = /\A(\d+)x(\d+)#\w*\z/

  def update_file_thumbnail
    thumb_key = params.require(:thumb_key)
    x = params.require(:x)
    y = params.require(:y)

    # The crop offset is relative, so it fits every size of the same ratio (e.g. the retina one).
    same_ratio_thumb_keys(thumb_key).each do |key|
      thumb = @image.thumbnail_sizes[key]

      if thumb[:x] != x || thumb[:y] != y
        @image.thumb(key, force: true, x:, y:)
      end
    end

    render_record(@image.reload, Folio::Console::FileSerializer)
  end

  def destroy_file_thumbnail
    thumb_key = params.require(:thumb_key)
    thumb = @image.thumbnail_sizes[thumb_key]

    if thumb
      Folio::DeleteThumbnailsJob.perform_later({ thumb_key => thumb })
      @image.update(thumbnail_sizes: @image.thumbnail_sizes.without(thumb_key))
    end

    render_record(@image, Folio::Console::FileSerializer)
  end

  private
    def same_ratio_thumb_keys(thumb_key)
      ratio = crop_ratio(thumb_key)
      return [thumb_key] unless ratio

      @image.thumbnail_sizes.keys.select do |key|
        next true if key == thumb_key

        key_ratio = crop_ratio(key)
        key_ratio && (key_ratio - ratio).abs / ratio <= CROP_RATIO_TOLERANCE
      end
    end

    def crop_ratio(thumb_key)
      match = thumb_key.to_s.match(CROP_KEY_PATTERN)
      return unless match

      width, height = match.captures.map(&:to_i)
      width.to_f / height if width.positive? && height.positive?
    end
end
