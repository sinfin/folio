# frozen_string_literal: true

require "test_helper"

class Folio::S3::CreateFileJobTest < ActiveJob::TestCase
  class FakeRecord
    FakeError = Struct.new(:type)

    attr_accessor :slug, :save_calls

    def initialize(sequence)
      @sequence = sequence.dup
      @save_calls = 0
      @slug_errors = []
    end

    def save
      @save_calls += 1
      outcome = @sequence.shift || :ok

      case outcome
      when :ok
        true
      when :validation_conflict
        @slug_errors = [FakeError.new(:taken)]
        false
      when :db_conflict
        raise ActiveRecord::RecordNotUnique.new("duplicate key value violates unique constraint")
      when :other_error
        @slug_errors = [FakeError.new(:other)]
        false
      else
        false
      end
    end

    def errors
      { slug: @slug_errors }
    end
  end

  test "video upload falls back to download flow for local file system" do
    # In test env with FileDataStore, video upload should use the standard download path
    # (S3 copy path is only for actual S3 storage)
    s3_path = "test_video.mp4"

    # Create a temp file simulating S3 uploaded file
    source_path = "#{Folio::S3::Client::LOCAL_TEST_PATH}/#{s3_path}"
    FileUtils.mkdir_p(File.dirname(source_path))
    fixture_path = Folio::Engine.root.join("test/fixtures/folio/blank.mp4").to_s
    FileUtils.cp(fixture_path, source_path)

    site = get_any_site

    Folio::S3::CreateFileJob.perform_now(
      s3_path: s3_path,
      type: "Folio::File::Video",
      attributes: { site_id: site.id }
    )

    # File should be created successfully via download path
    created_video = Folio::File::Video.last
    assert created_video.present?, "Video should be created"
    assert created_video.file_uid.present?, "Video should have file_uid"
    assert created_video.file_name.present?, "Video should have file_name"
  ensure
    FileUtils.rm_f(source_path) if source_path
  end

  test "successful image upload registers processed S3 path" do
    s3_path = "processed_upload/test_image.gif"
    source_path = "#{Folio::S3::Client::LOCAL_TEST_PATH}/#{s3_path}"
    FileUtils.mkdir_p(File.dirname(source_path))
    FileUtils.cp(Folio::Engine.root.join("test/fixtures/folio/test.gif"), source_path)

    site = get_any_site

    assert_difference("Folio::File::Image.count", 1) do
      Folio::S3::CreateFileJob.perform_now(
        s3_path:,
        type: "Folio::File::Image",
        attributes: { site_id: site.id }
      )
    end

    file = Folio::File::Image.order(:created_at).last
    cache_key = Folio::S3::CreateFileJob.new.send(:processed_upload_cache_key, s3_path)
    cached = Rails.cache.read(cache_key)

    assert_equal file.id, cached["file_id"]
    assert_equal file.class.to_s, cached["file_type"]
    assert_equal false, cached["replacing_file"]
  ensure
    FileUtils.rm_f(source_path) if source_path
    Rails.cache.delete(cache_key) if cache_key
  end

  test "uses S3 path and type as uniqueness scope" do
    image_job = build_upload_job(s3_path: "tmp/session/a/image.jpg",
                                 type: "Folio::File::Image",
                                 message_bus_client_id: "client-1")
    same_upload_job = build_upload_job(s3_path: "tmp/session/a/image.jpg",
                                       type: "Folio::File::Image",
                                       message_bus_client_id: "client-2")
    other_path_job = build_upload_job(s3_path: "tmp/session/b/image.jpg",
                                      type: "Folio::File::Image",
                                      message_bus_client_id: "client-1")
    other_type_job = build_upload_job(s3_path: "tmp/session/a/image.jpg",
                                      type: "Folio::File::Video",
                                      message_bus_client_id: "client-1")

    assert_equal image_job.lock_key_arguments, same_upload_job.lock_key_arguments
    assert_not_equal image_job.lock_key_arguments, other_path_job.lock_key_arguments
    assert_not_equal image_job.lock_key_arguments, other_type_job.lock_key_arguments
  end

  test "uses runtime-only uniqueness lock for direct uploads" do
    assert_equal ActiveJob::Uniqueness::Strategies::WhileExecuting,
                 Folio::S3::CreateFileJob.lock_strategy_class
    assert_equal 10.minutes, Folio::S3::CreateFileJob.lock_options[:lock_ttl]
  end

  test "keeps delete jobs locked from enqueue to execution" do
    assert_equal ActiveJob::Uniqueness::Strategies::UntilAndWhileExecuting,
                 Folio::S3::DeleteJob.lock_strategy_class
  end

  test "video upload uses S3 server-side copy when on real S3 storage" do
    site = get_any_site
    s3_path = "uploads/test_video.mp4"

    fake_head = Struct.new(:content_length, :content_type).new(5_000_000, "video/mp4")
    copy_source_key = nil

    job = Folio::S3::CreateFileJob.new
    job.define_singleton_method(:use_local_file_system?) { false }

    # Stub before_validation :set_video_file_dimensions — it calls file_url_or_path which tries
    # to fetch the Dragonfly-generated UID from FileDataStore (no actual file exists there).
    # Provide fake dimensions so file_width/file_height validations pass.
    Folio::File::Video.define_method(:set_video_file_dimensions) do
      self.file_width = 1280
      self.file_height = 720
      self.file_track_duration = 0
    end

    job.stub(:test_aware_s3_exists?, true) do
      job.stub(:s3_copy_object, ->(source_key:, dest_key:) { copy_source_key = source_key }) do
        job.stub(:s3_head_object, fake_head) do
          job.stub(:test_aware_s3_delete, nil) do
            job.perform(s3_path: s3_path, type: "Folio::File::Video", attributes: { site_id: site.id })
          end
        end
      end
    end

    created_video = Folio::File::Video.last
    assert created_video.present?, "Video should be created"
    assert created_video.file_uid.present?, "Video should have a Dragonfly UID"
    assert_equal "test_video.mp4", created_video.file_name
    assert_equal 5_000_000, created_video.file_size
    assert_equal "video/mp4", created_video.file_mime_type
    assert_includes copy_source_key, s3_path, "s3_copy_object should have been called with the source path"
  ensure
    Folio::File::Video.remove_method(:set_video_file_dimensions)
  end

  test "session attachment upload broadcasts success instead of raising" do
    s3_path = "test_session_attachment.jpg"
    source_path = "#{Folio::S3::Client::LOCAL_TEST_PATH}/#{s3_path}"
    FileUtils.mkdir_p(File.dirname(source_path))
    FileUtils.cp(Folio::Engine.root.join("test/fixtures/folio/test.jpg"), source_path)

    job = Folio::S3::CreateFileJob.new
    broadcasts = []
    job.define_singleton_method(:broadcast) { |data| broadcasts << data }

    job.perform(s3_path:,
                type: "Dummy::SessionAttachment::Image",
                message_bus_client_id: "client-1",
                web_session_id: "session-1",
                attributes: {})

    attachment = Folio::SessionAttachment::Base.find_by!(web_session_id: "session-1")
    success = broadcasts.find { |b| b[:type] == "success" }

    assert success.present?, "expected a success broadcast"
    assert_equal attachment.hash_id, success.dig(:file, :attributes, :id)
  ensure
    FileUtils.rm_f(source_path) if source_path
  end

  test "save_file_with_slug_retry succeeds after validation slug conflict" do
    job = Folio::S3::CreateFileJob.new
    fake = FakeRecord.new([:validation_conflict, :ok])
    job.instance_variable_set(:@file, fake)

    assert job.send(:save_file_with_slug_retry)
    assert_equal 2, fake.save_calls
  end

  test "save_file_with_slug_retry succeeds after DB unique violation" do
    job = Folio::S3::CreateFileJob.new
    fake = FakeRecord.new([:db_conflict, :ok])
    job.instance_variable_set(:@file, fake)

    assert job.send(:save_file_with_slug_retry)
    assert_equal 2, fake.save_calls
  end

  test "save_file_with_slug_retry returns false on non-slug errors" do
    job = Folio::S3::CreateFileJob.new
    fake = FakeRecord.new([:other_error])
    job.instance_variable_set(:@file, fake)

    assert_not job.send(:save_file_with_slug_retry)
    assert_equal 1, fake.save_calls
  end

  private
    def build_upload_job(**kwargs)
      Folio::S3::CreateFileJob.new(attributes: {}, **kwargs)
    end
end
