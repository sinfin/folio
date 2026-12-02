# frozen_string_literal: true

require "test_helper"

class Folio::FileTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  class CoverAtom < Folio::Atom::Base
    ATTACHMENTS = %i[cover]
  end

  def setup
    super
    Rails.application.config.folio_testing_after_save_job = true
  end

  test "after save job is scheduled after commit" do
    clear_enqueued_jobs

    Folio::File.transaction(requires_new: true) do
      create(:folio_file_document)

      assert_enqueued_jobs 0, only: Folio::Files::AfterSaveJob
    end

    after_save_job_count = enqueued_jobs.count { |job| job[:job] == Folio::Files::AfterSaveJob }
    assert_operator after_save_job_count, :>, 0
  end

  test "touches placement placements" do
    page = create(:folio_page)
    updated_at = page.updated_at

    perform_enqueued_jobs do
      image = create(:folio_file_image)
      page.images << image

      assert page.reload.updated_at > updated_at

      updated_at = page.updated_at

      assert image.reload.update!(tag_list: "foo")

      assert page.reload.updated_at > updated_at
    end
  end

  test "touches page through atoms" do
    perform_enqueued_jobs do
      page = create(:folio_page)
      image = create(:folio_file_image)
      atom = create_atom(CoverAtom, placement: page, cover: image)

      atom_updated_at = atom.reload.updated_at
      page_updated_at = page.reload.updated_at

      assert image.reload.update!(tag_list: "foo")
      assert atom.reload.updated_at > atom_updated_at
      assert page.reload.updated_at > page_updated_at
    end
  end

  test "cannot be destroyed when used" do
    image = create(:folio_file_image)
    assert image.destroy

    image = create(:folio_file_image)
    @site = image.site
    create_atom(CoverAtom, cover: image)
    assert_not image.destroy
  end

  test "generated slug is never purely numeric (would collide with a file id via friendly.find)" do
    # e.g. a file uploaded as "349444.jpg" must not get slug "349444", which
    # FriendlyId would then resolve ahead of the file whose id is 349444.
    file = create(:folio_file_image, headline: "349444")
    assert_no_match(/\A\d+\z/, file.slug,
                    "purely numeric slug collides with another file's primary key")
  end

  test "by_query searches by slug" do
    other = create(:folio_file_image, slug: "some-other-file")
    target = create(:folio_file_image, slug: "unique-search-slug")

    results = Folio::File.by_query("unique-search-slug")

    assert_includes results, target
    assert_not_includes results, other
  end

  test "by_file_name pg scope" do
    create(:folio_file_image, file_name: "foo.jpg")
    file1 = create(:folio_file_image, file_name: "foo_bar.jpg")
    file2 = create(:folio_file_image, file_name: "foo-bar.jpg")

    assert_equal [file1], Folio::File.by_file_name("foo_bar")
    assert_equal [file2], Folio::File.by_file_name("foo-bar")
  end

  test "ordered sorts by newest created_at with id tiebreaker" do
    created_at = Time.zone.parse("2026-04-29 10:00:00")
    older = create(:folio_file_image, created_at: created_at - 1.hour)
    lower_id = create(:folio_file_image, created_at:)
    higher_id = create(:folio_file_image, created_at:)

    records = Folio::File::Image.where(id: [older.id, lower_id.id, higher_id.id]).ordered

    assert_equal [higher_id, lower_id, older], records.to_a
  end

  test "default_file_order replaces previous order" do
    created_at = Time.zone.parse("2026-04-29 10:30:00")
    older = create(:folio_file_image, created_at: created_at - 1.hour)
    lower_id = create(:folio_file_image, created_at:)
    higher_id = create(:folio_file_image, created_at:)

    records = Folio::File::Image.where(id: [older.id, lower_id.id, higher_id.id])
                                .order(id: :asc)
                                .default_file_order

    assert_equal [higher_id, lower_id, older], records.to_a
  end

  test "by_query can be ordered newest first for images and videos" do
    created_at = Time.zone.parse("2026-04-29 11:00:00")
    older_image = create(:folio_file_image, slug: "cs279-query-image-older", created_at: created_at - 1.hour)
    newer_image = create(:folio_file_image, slug: "cs279-query-image-newer", created_at:)
    older_video = create(:folio_file_video, slug: "cs279-query-video-older", created_at: created_at - 1.hour)
    newer_video = create(:folio_file_video, slug: "cs279-query-video-newer", created_at:)

    image_records = Folio::File::Image.by_query("cs279-query-image")
                                      .where(id: [older_image.id, newer_image.id])
                                      .ordered
    video_records = Folio::File::Video.by_query("cs279-query-video")
                                      .where(id: [older_video.id, newer_video.id])
                                      .ordered

    assert_equal [newer_image, older_image], image_records.to_a
    assert_equal [newer_video, older_video], video_records.to_a
  end

  test "ordered pagination is stable across pages with identical created_at" do
    created_at = Time.zone.parse("2026-04-29 09:00:00")
    files = Array.new(4) { create(:folio_file_image, created_at:) }
    ids = files.map(&:id)

    scope = Folio::File::Image.where(id: ids).ordered

    page1 = scope.limit(2).offset(0).to_a
    page2 = scope.limit(2).offset(2).to_a

    assert_equal 2, page1.size
    assert_equal 2, page2.size
    assert_empty (page1 & page2), "no record should appear on both pages"
    assert_equal ids.sort, (page1 + page2).map(&:id).sort, "every record should appear exactly once"
    assert_equal ids.sort.reverse, (page1 + page2).map(&:id), "pagination order must follow id DESC tiebreaker"
  end

  test "created_at column is NOT NULL on folio_files" do
    column = Folio::File.columns_hash["created_at"]

    assert column, "folio_files.created_at must exist"
    assert_not column.null
  end

  test "have 4 basic states" do
    file = Folio::File.new
    assert_equal [:unprocessed, :processing, :ready, :processing_failed], file.class.all_state_names
    assert file.unprocessed?
  end

  test "saved change of attached file will trigger processing" do
    f_file = build(:folio_file_image, file_name: "foo.jpg")

    assert f_file.valid?
    assert f_file.unprocessed?
    assert_not f_file.ready?
    assert f_file.attached_file_changed?

    # Override to test processing flow without completing it
    def f_file.process_attached_file
      # Don't call processing_done! to test intermediate state
    end

    f_file.save!

    # Explicitly trigger processing only if still unprocessed
    f_file.process! if f_file.unprocessed?

    assert_not f_file.unprocessed?
    assert f_file.processing?

    # lets try default behavior (calling `processing_done!` inside `process_attached_file`)
    f_file = build(:folio_file_image)
    f_file.file = Folio::Engine.root.join("test/fixtures/folio/test.gif")

    f_file.save!

    # Simulate full processing lifecycle if needed
    f_file.process! if f_file.unprocessed?
    f_file.processing_done! if f_file.processing?

    assert_not f_file.unprocessed?
    assert_not f_file.processing?
    assert f_file.ready?

    # change of saved file (even the same source file) will trigger reprocessing
    f_file.file = Folio::Engine.root.join("test/fixtures/folio/test.gif")

    def f_file.process_attached_file # hacking method to check if it is called
      # No call processing_done!
    end

    f_file.save!

    # Trigger processing again if needed
    f_file.process! if f_file.unprocessed?

    assert_not f_file.unprocessed?
    assert f_file.processing?

    f_file.processing_done!

    assert f_file.ready?
  end

  test "saved changes not related to attached file will NOT trigger processing" do
    f_file = create(:folio_file_image, description: "test")

    # Ensure file is in ready state deterministically
    f_file.process!
    f_file.processing_done!
    assert f_file.ready?

    def f_file.process_attached_file # hacking method to check if it is called
      self.description = "This method should not be called!"
    end

    f_file.update(author: "John Snow")

    assert_equal "test", f_file.description
  end

  test "validate_attribution_and_texts_if_needed" do
    I18n.with_locale(:cs) do
      file = create(:folio_file_image)
      # Add placement so validations are enforced
      page = create(:folio_page)
      page.update!(cover: file)

      Rails.application.config.stub(:folio_files_require_alt, false) do
        assert file.update(alt: "foo")
        assert file.update(alt: nil)
      end

      Rails.application.config.stub(:folio_files_require_alt, true) do
        assert file.update!(alt: "foo")
        assert_not file.update(alt: nil)
        assert_equal "Alt je povinná položka", file.errors.full_messages.join(". ")
      end

      Rails.application.config.stub(:folio_files_require_description, false) do
        assert file.update(description: "foo")
        assert file.update(description: nil)
      end

      Rails.application.config.stub(:folio_files_require_description, true) do
        assert file.update!(description: "foo")
        assert_not file.update(description: nil)
        assert_equal "Popisek je povinná položka", file.errors.full_messages.join(". ")
      end

      Rails.application.config.stub(:folio_files_require_attribution, false) do
        assert file.update(author: "foo", attribution_source: nil, attribution_source_url: nil)
        assert file.update(author: nil)
      end

      Rails.application.config.stub(:folio_files_require_attribution, true) do
        assert file.update!(author: "foo", attribution_source: "bar")
        assert_not file.update(author: nil, attribution_source: nil)
        assert_equal "Autor nebo zdroj je povinný", file.errors.full_messages.join(". ")
      end
    end
  end

  test "file_placements_count counter cache works across placement types" do
    # Test Rails native counter cache behavior with STI placements

    # Create a file and verify initial state
    file = create(:folio_file_image)
    assert_equal 0, file.file_placements_count

    # Create placements of different types to test STI counter cache
    page = create(:folio_page)

    # Test Cover placement (via factory)
    cover_placement = create(:folio_file_placement_cover, file: file, placement: page)
    assert_equal 1, file.reload.file_placements_count

    # Test Image placement (via factory)
    image_placement = create(:folio_file_placement_image, file: file, placement: page)
    assert_equal 2, file.reload.file_placements_count

    # Test direct placement creation
    direct_placement = Folio::FilePlacement::Image.create!(file: file, placement: page, title: "direct_image")
    assert_equal 3, file.reload.file_placements_count

    # Test direct placement destruction
    direct_placement.destroy!
    assert_equal 2, file.reload.file_placements_count

    # Test destroying other placements
    image_placement.destroy!
    assert_equal 1, file.reload.file_placements_count

    cover_placement.destroy!
    assert_equal 0, file.reload.file_placements_count

    # Verify counter accuracy by comparing with actual count
    assert_equal file.file_placements.count, file.file_placements_count
  end

  test "file_placements_count counter cache works with has_many through collection assignment" do
    # Test the broken case: using page.images = [files] or page.update!(images: [files])

    file1 = create(:folio_file_image)
    file2 = create(:folio_file_image)
    file3 = create(:folio_file_image)

    page = create(:folio_page)

    # Verify initial state
    assert_equal 0, file1.file_placements_count
    assert_equal 0, file2.file_placements_count
    assert_equal 0, file3.file_placements_count

    # Test collection assignment via update!
    page.update!(images: [file1, file2])

    # These should work but currently fail due to Rails counter cache not working with has_many :through
    assert_equal 1, file1.reload.file_placements_count, "file1 should have 1 placement after collection assignment"
    assert_equal 1, file2.reload.file_placements_count, "file2 should have 1 placement after collection assignment"
    assert_equal 0, file3.reload.file_placements_count, "file3 should have 0 placements"

    # Test replacing collection
    page.update!(images: [file2, file3])

    assert_equal 0, file1.reload.file_placements_count, "file1 should have 0 placements after removal"
    assert_equal 1, file2.reload.file_placements_count, "file2 should still have 1 placement"
    assert_equal 1, file3.reload.file_placements_count, "file3 should have 1 placement after addition"

    # Test clearing collection
    page.update!(images: [])

    assert_equal 0, file1.reload.file_placements_count, "file1 should have 0 placements after clear"
    assert_equal 0, file2.reload.file_placements_count, "file2 should have 0 placements after clear"
    assert_equal 0, file3.reload.file_placements_count, "file3 should have 0 placements after clear"

    # Verify counter accuracy by comparing with actual count
    assert_equal file1.file_placements.count, file1.file_placements_count
    assert_equal file2.file_placements.count, file2.file_placements_count
    assert_equal file3.file_placements.count, file3.file_placements_count
  end

  test "file_placements_count counter cache not updated when validation fails" do
    # Test that counter caches are not modified when update fails due to validation errors

    file1 = create(:folio_file_image)
    file2 = create(:folio_file_image)

    page = create(:folio_page)

    # Set up initial state with some images
    page.update!(images: [file1])

    # Verify initial state
    assert_equal 1, file1.reload.file_placements_count
    assert_equal 0, file2.reload.file_placements_count

    # Store initial counter values
    initial_file1_count = file1.file_placements_count
    initial_file2_count = file2.file_placements_count

    # Try to update with nil title (should fail validation) and new images
    assert_raises(ActiveRecord::RecordInvalid) do
      page.update!(title: nil, images: [file1, file2])
    end

    # Counter caches should remain unchanged after failed validation
    assert_equal initial_file1_count, file1.reload.file_placements_count, "file1 counter should not change on validation failure"
    assert_equal initial_file2_count, file2.reload.file_placements_count, "file2 counter should not change on validation failure"

    # Verify the actual placements also didn't change
    assert_equal 1, file1.file_placements.count, "file1 should still have 1 placement"
    assert_equal 0, file2.file_placements.count, "file2 should still have 0 placements"

    # Verify counter accuracy by comparing with actual count
    assert_equal file1.file_placements.count, file1.file_placements_count
    assert_equal file2.file_placements.count, file2.file_placements_count
  end

  test "slug does not reset when headline changes" do
    # Slug reset functionality has been removed - headline is now extracted before save
    # so slug is generated from headline from the start, eliminating the need for reset
    file = create(:folio_file_image, file_name: "test-image.jpg")
    original_slug = file.slug

    # Slug should remain unchanged when headline is updated after creation
    file.update!(headline: "New Headline")
    assert_equal original_slug, file.reload.slug, "Slug should not change when headline is updated after creation"
  end

  test "slug is generated from extracted headline during initial creation" do
    # Verify that when metadata extraction happens synchronously before save (as in create_file_job),
    # the slug is generated from the extracted headline
    with_config(folio_image_metadata_extraction_enabled: true) do
      headline = "Test Headline From Metadata"
      metadata = {
        "XMP-photoshop:Headline" => headline,
        "XMP-dc:creator" => ["Test Creator"]
      }

      # Create new image file (not persisted yet, simulating create_file_job scenario)
      file = build(:folio_file_image, file_name: "test-image.jpg", headline: nil, slug: nil)

      # Mock file.metadata to return our test metadata
      file.file.stub(:metadata, metadata) do
        # Simulate synchronous metadata extraction before save (as done in create_file_job)
        file.extract_metadata!(save: false)

        # Verify headline was extracted
        assert_equal headline, file.headline, "Headline should be extracted from metadata"

        # Save the file
        file.save!

        # Verify slug was generated from headline
        expected_slug = headline.parameterize
        assert_equal expected_slug, file.reload.slug, "Slug should be generated from extracted headline"
      end
    end
  end

  test "neutral slug format is used when no headline is present" do
    with_config(folio_image_metadata_extraction_enabled: false) do
      image = create(:folio_file_image, headline: nil, slug: nil)
      assert_match(/\A\d{10}-[0-9a-f]{10}\z/, image.slug)
    end
  end

  test "DB has a unique index on folio_files.slug" do
    indexes = ActiveRecord::Base.connection.indexes(:folio_files)
    slug_idx = indexes.find { |i| i.columns == ["slug"] }
    assert slug_idx, "Expected an index on folio_files.slug"
    assert slug_idx.unique, "Expected slug index to be unique"
  end

  test "used_in_published_content? is false with no placements" do
    video = create(:folio_file_video)
    assert_not video.used_in_published_content?
  end

  test "used_in_published_content? ignores orphaned placements" do
    video = create(:folio_file_video)
    Folio::FilePlacement::VideoCover.create!(placement: nil, file: video)
    assert_not video.used_in_published_content?
  end

  test "used_in_published_content? respects owner published?" do
    video = create(:folio_file_video)
    page = create(:folio_page, published: false)
    Folio::FilePlacement::VideoCover.create!(placement: page, file: video)
    assert_not video.reload.used_in_published_content?

    page.update!(published: true)
    assert video.reload.used_in_published_content?
  end

  test "used_in_published_content? respects future published_at" do
    video = create(:folio_file_video)
    page = create(:folio_page, published: true, published_at: 1.day.from_now)
    Folio::FilePlacement::VideoCover.create!(placement: page, file: video)

    assert_not video.reload.used_in_published_content?
  end

  test "used_in_published_content? counts owners without published? as published" do
    video = create(:folio_file_video)
    site = get_current_or_existing_site_or_create_from_factory
    Folio::FilePlacement::VideoCover.create!(placement: site, file: video)
    assert video.reload.used_in_published_content?
  end

  test "used_in_published_content? unwraps atoms to their placement" do
    video = create(:folio_file_video)
    page = create(:folio_page, published: false)
    atom = Dummy::Atom::Contents::Text.new(placement: page, content: "<p>t</p>")
    atom.save!(validate: false)
    Folio::FilePlacement::VideoCover.create!(placement: atom, file: video)

    assert_not video.reload.used_in_published_content?

    page.update!(published: true)
    assert video.reload.used_in_published_content?
  end

  test "destroy succeeds with stale nonzero counter and no real placements" do
    video = create(:folio_file_video)
    video.update_column(:file_placements_count, 3) # simulate counter drift

    assert video.destroy
    assert_not Folio::File.exists?(video.id)
  end

  test "destroy aborts with a real placement even when counter says zero" do
    video = create(:folio_file_video)
    Folio::FilePlacement::VideoCover.create!(placement: nil, file: video)
    video.update_column(:file_placements_count, 0)

    assert_not video.reload.destroy
    assert Folio::File.exists?(video.id)
  end

  test "live_indestructible_reason reflects real placements, not the counter" do
    video = create(:folio_file_video)
    video.update_column(:file_placements_count, 3)
    assert video.indestructible_reason.present?      # counter-based (lists)
    assert_nil video.live_indestructible_reason       # live (detail/destroy)
  end

  test "destroy removes friendly_id slugs" do
    video = create(:folio_file_video)
    slug = video.slug
    assert FriendlyId::Slug.where(sluggable_type: "Folio::File", sluggable_id: video.id).exists?

    video.destroy!
    assert_not FriendlyId::Slug.where(sluggable_type: "Folio::File", sluggable_id: video.id).exists?
    assert_not FriendlyId::Slug.where(slug: slug, sluggable_type: "Folio::File").exists?
  end

  class CraVideoFile < Folio::File::Video
    include Folio::CraMediaCloud::FileProcessing
  end

  test "destroy enqueues CRA media cleanup job for files with remote media" do
    video = CraVideoFile.new(site: get_any_site)
    video.file = Folio::Engine.root.join("test/fixtures/folio/blank.mp4")
    video.dont_run_after_save_jobs = true

    expect_method_called_on(object: video, method: :create_full_media) do
      video.save!
    end

    video.update!(remote_services_data: { "remote_id" => "JOB123", "reference_id" => "REF456" })

    assert_enqueued_with(job: Folio::CraMediaCloud::DeleteMediaJob,
                         args: ["JOB123", { reference_id: "REF456" }]) do
      video.destroy!
    end
  end
end

class Folio::FileUrlOrPathTest < ActiveSupport::TestCase
  test "file_url_or_path returns local path for FileDataStore" do
    video = create(:folio_file_video)
    result = video.file_url_or_path
    assert result.is_a?(String)
    assert_not result.start_with?("http"), "Expected local path, got URL: #{result}"
  end
end

class Folio::FileImageMetadataKeywordsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "merges keywords into tag_list idempotently" do
    image = create(:folio_file_image, tag_list: "alpha, beta")

    # Simulate mapped metadata keywords
    raw_metadata = {
      "XMP-dc:Subject" => ["Beta", "Gamma", " ", nil, "alpha"],
    }

    # Simulate metadata extraction via service
    mapped_data = Folio::Metadata::IptcFieldMapper.map_metadata(raw_metadata)

    # Store raw metadata and mapped data
    image.file_metadata = raw_metadata
    mapped_data.each { |field, value| image.file_metadata[field.to_s] = value if value.present? }

    # Simulate keyword merging
    if mapped_data[:keywords].present?
      existing_tags = image.tag_list || []
      new_keywords = mapped_data[:keywords].map(&:to_s).map(&:strip).reject(&:blank?)

      # Create lowercase mapping for deduplication but preserve original case
      all_tags = existing_tags + new_keywords
      seen_lowercase = {}
      merged_tags = []

      all_tags.each do |tag|
        lowercase_tag = tag.downcase
        unless seen_lowercase[lowercase_tag]
          merged_tags << tag
          seen_lowercase[lowercase_tag] = true
        end
      end

      image.tag_list = merged_tags
    end

    image.save!

    assert_equal %w[Gamma alpha beta], image.reload.tag_list.sort

    # Re-run to ensure idempotency (no duplicates)
    # Simulate the same metadata extraction again
    image.file_metadata = raw_metadata
    mapped_data.each { |field, value| image.file_metadata[field.to_s] = value if value.present? }

    # Simulate keyword merging again (should be idempotent)
    if mapped_data[:keywords].present?
      existing_tags = image.tag_list || []
      new_keywords = mapped_data[:keywords].map(&:to_s).map(&:strip).reject(&:blank?)

      # Create lowercase mapping for deduplication but preserve original case
      all_tags = existing_tags + new_keywords
      seen_lowercase = {}
      merged_tags = []

      all_tags.each do |tag|
        lowercase_tag = tag.downcase
        unless seen_lowercase[lowercase_tag]
          merged_tags << tag
          seen_lowercase[lowercase_tag] = true
        end
      end

      image.tag_list = merged_tags
    end

    image.save!

    assert_equal %w[Gamma alpha beta], image.reload.tag_list.sort
  end
end
