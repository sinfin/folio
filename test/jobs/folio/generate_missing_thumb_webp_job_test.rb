# frozen_string_literal: true

require "test_helper"

class Folio::GenerateMissingThumbWebpJobTest < ActiveJob::TestCase
  SIZE = "100x100#"

  test "stores webp under the thumbnail_store_options path_base" do
    image = create(:folio_file_image)
    generate_thumbnail_without_webp(image)
    path_base = "custom/#{SecureRandom.hex(8)}"
    image.define_singleton_method(:thumbnail_store_options) { { path_base: } }

    Folio::GenerateMissingThumbWebpJob.perform_now(image)

    assert_equal "#{path_base}/100x100Hc/test.webp", image.reload.thumbnail_sizes[SIZE][:webp_uid]
  end

  test "stores webp with private store options and marks the thumbnail private" do
    image = create(:folio_file_image)
    generate_thumbnail_without_webp(image)
    path_base = "private/#{SecureRandom.hex(8)}"
    image.define_singleton_method(:thumbnail_store_options) do
      { path_base:, headers: { "x-amz-acl" => "private" }, private: true }
    end

    write_options = capture_datastore_write_options do
      Folio::GenerateMissingThumbWebpJob.perform_now(image)
    end

    assert_equal [{ headers: { "x-amz-acl" => "private" }, path: "#{path_base}/100x100Hc/test.webp" }],
                 write_options
    assert image.reload.thumbnail_sizes[SIZE][:private]
  end

  test "stores session attachment webp privately under its path" do
    attachment = create(:folio_session_attachment_image)
    generate_thumbnail_without_webp(attachment)

    write_options = capture_datastore_write_options do
      Folio::GenerateMissingThumbWebpJob.perform_now(attachment.reload)
    end

    assert_equal [{ headers: { "x-amz-acl" => "private" },
                    path: "session_attachments/#{attachment.hash_id}/100x100Hc/test.webp" }],
                 write_options
  end

  test "stores webp next to its thumbnail when thumbnail data has no gravity" do
    image = create(:folio_file_image, default_gravity: "north")
    path_base = "custom/#{SecureRandom.hex(8)}"
    image.define_singleton_method(:thumbnail_store_options) { { path_base: } }
    generate_thumbnail_without_webp(image)
    image.update_column(:thumbnail_sizes, image.reload.thumbnail_sizes.transform_values { |data| data.except(:gravity) })

    Folio::GenerateMissingThumbWebpJob.perform_now(image)

    data = image.reload.thumbnail_sizes[SIZE]
    assert_equal "#{path_base}/100x100Hn", File.dirname(data[:webp_uid])
    assert_equal File.dirname(data[:uid]), File.dirname(data[:webp_uid])
  end

  test "stores webp without options when the image has no thumbnail_store_options" do
    image = create(:folio_file_image)
    generate_thumbnail_without_webp(image)

    write_options = capture_datastore_write_options do
      Folio::GenerateMissingThumbWebpJob.perform_now(image)
    end

    assert_equal [{}], write_options
    assert_match(/\.webp\z/, image.reload.thumbnail_sizes[SIZE][:webp_url])
  end

  private
    def generate_thumbnail_without_webp(image)
      Folio::GenerateThumbnailJob.perform_now(image, SIZE, Folio::Thumbnails::DEFAULT_QUALITY, force: true)

      thumbnail_sizes = image.reload.thumbnail_sizes.transform_values do |data|
        data.except(:webp_uid, :webp_url, :webp_signature)
      end
      image.update_column(:thumbnail_sizes, thumbnail_sizes)
    end

    def capture_datastore_write_options(&block)
      datastore = Dragonfly.app.datastore
      write = datastore.method(:write)
      write_options = []

      datastore.stub(:write, ->(content, opts = {}) { write_options << opts; write.call(content, opts) }, &block)

      write_options
    end
end
