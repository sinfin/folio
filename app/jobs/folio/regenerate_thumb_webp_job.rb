# frozen_string_literal: true

class Folio::RegenerateThumbWebpJob < Folio::ApplicationJob
  queue_as :slow

  discard_on ActiveJob::DeserializationError

  unique :until_and_while_executing

  def perform(image)
    return if image.file_mime_type.include?("svg")

    # need to reload here because of parallel jobs
    image.reload
    thumbnail_sizes = image.thumbnail_sizes
    return unless thumbnail_sizes.present?

    image.with_lock do
      changed = false

      thumbnail_sizes.each do |size, data|
        next unless data[:uid]
        Dragonfly.app.destroy(data[:webp_uid]) if data[:webp_uid]
        thumbnail_sizes[size] = add_webp_thumb(image, size, data)
        changed = true
      end

      if changed
        image.thumbnail_sizes = thumbnail_sizes
        image.try(:dont_run_after_save_jobs=, true)
        image.save!(validate: false)
      end
    end
  end



  private
    def add_webp_thumb(image, size, data)
      thumbnail = Dragonfly.app.fetch(data[:uid])
      storage = Folio::Thumbnails::Storage.new(image:, size:, gravity: data[:gravity])

      # signed URLs work for public files too, so a private WebP must not leave the thumbnail public
      data.merge(storage.store_webp(thumbnail), private: data[:private] || storage.private?)
    end
end
