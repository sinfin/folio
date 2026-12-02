# frozen_string_literal: true

require "test_helper"

class Folio::SessionAttachmentTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "type" do
    id = "123"
    image = Folio::Engine.root.join("test/fixtures/folio/test.gif")

    assert_not Folio::SessionAttachment::Base.new(web_session_id: id,
                                                  file: image).valid?

    assert_not Folio::SessionAttachment::Document.new(web_session_id: id,
                                                      file: image).valid?

    assert_not Folio::SessionAttachment::Image.new(web_session_id: id,
                                                   file: image).valid?

    assert Dummy::SessionAttachment::Document.new(web_session_id: id,
                                                  file: image).valid?

    assert Dummy::SessionAttachment::Image.new(web_session_id: id,
                                               file: image).valid?
  end

  test "image format validation" do
    id = "123"
    image = Folio::Engine.root.join("test/fixtures/folio/test.gif")
    doc = Folio::Engine.root.join("test/fixtures/folio/empty.pdf")

    assert Dummy::SessionAttachment::Image.new(web_session_id: id,
                                               file: image).valid?

    assert_not Dummy::SessionAttachment::Image.new(web_session_id: id,
                                                   file: doc).valid?
  end

  test "signs urls of its private thumbnails after reload" do
    attachment = create(:folio_session_attachment_image)
    Folio::GenerateThumbnailJob.perform_now(attachment, "100x100#", Folio::Thumbnails::DEFAULT_QUALITY, force: true)
    attachment = Dummy::SessionAttachment::Image.find(attachment.id)
    datastore = Dragonfly.app.datastore
    url_for = datastore.method(:url_for)
    url_options = []

    datastore.stub(:url_for, ->(uid, opts = {}) { url_options << opts; url_for.call(uid, opts) }) do
      attachment.thumbs_hash_with_rewritten_urls(attachment.thumbnail_sizes["100x100#"])
    end

    assert_equal 2, url_options.count { |opts| opts[:expires] }
  end

  test "deletes its thumbnail files after reload" do
    attachment = create(:folio_session_attachment_image)
    Folio::GenerateThumbnailJob.perform_now(attachment, "100x100#", Folio::Thumbnails::DEFAULT_QUALITY, force: true)
    thumbnail_sizes = Dummy::SessionAttachment::Image.find(attachment.id).thumbnail_sizes
    data = thumbnail_sizes["100x100#"]

    perform_enqueued_jobs { Folio::DeleteThumbnailsJob.perform_later(thumbnail_sizes) }

    assert_nil Dragonfly.app.datastore.read(data["uid"])
    assert_nil Dragonfly.app.datastore.read(data["webp_uid"])
  end

  test "clear_unpaired!" do
    id = "123"
    image = Folio::Engine.root.join("test/fixtures/folio/test.gif")
    sa = Dummy::SessionAttachment::Image.create!(file: image,
                                                 web_session_id: id)
    assert_equal(1, Folio::SessionAttachment::Base.count)

    assert_difference("Folio::SessionAttachment::Base.count", 0) do
      Folio::SessionAttachment::Base.clear_unpaired!
    end

    assert_difference("Folio::SessionAttachment::Base.count", -1) do
      sa.update_column(:created_at, 3.days.ago)
      Folio::SessionAttachment::Base.clear_unpaired!
    end
  end
end
