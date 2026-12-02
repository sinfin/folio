# frozen_string_literal: true

class Folio::File < Folio::ApplicationRecord
  include Folio::DragonflyFormatValidation
  include Folio::FriendlyId
  include Folio::SanitizeFilename
  include Folio::Thumbnails
  include Folio::StiPreload
  include Folio::Taggable
  include Folio::HasAasmStates
  include Folio::BelongsToSite
  include Folio::S3::Client
  include Folio::FilesSharedAccrossSites if Rails.application.config.folio_shared_files_between_sites

  READY_STATE = :ready

  DEFAULT_GRAVITIES = %w[
    center
    east
    north
    south
    west
  ]

  CANCAN_MAPPINGS = {
    create: %i[
      create
      new
    ],
    update: %i[
      batch_update
      close_batch_form
      create_subtitle
      delete_subtitle
      destroy_file_thumbnail
      edit
      extract_metadata
      open_batch_form
      retranscribe_subtitles
      update
      update_file_thumbnail
      update_subtitle
      update_thumbnails_crop
    ],
    read: %i[
      additional_html
      batch_bar
      batch_download
      batch_download_failure
      batch_download_success
      cancel_batch_download
      file_picker_file_hash
      file_placements
      handle_batch_queue
      index
      index_for_modal
      index_for_picker
      new_subtitle_html
      pagination
      show
      subtitle_html
      subtitles_html
    ],
    destroy: %i[
      batch_delete
      destroy
    ]
  }

  scope :by_tags, -> (tags) do
    if tags.is_a?(String)
      tagged_with(tags.split(","))
    else
      tagged_with(tags)
    end
  end


  dragonfly_accessor :file do
    after_assign :sanitize_filename
  end

  # Relations
  has_many :file_placements, class_name: "Folio::FilePlacement::Base"
  has_many :placements, through: :file_placements # just for some type of file_placements!
  belongs_to :created_by_folio_user, class_name: "Folio::User",
                                     optional: true,
                                     inverse_of: :created_files

  # Validations
  validates :file, :type,
            presence: true

  validates :default_gravity,
            inclusion: { in: DEFAULT_GRAVITIES },
            allow_nil: true

  validate :validate_attribution_and_texts_if_needed

  # Scopes
  scope :ordered, -> { order(created_at: :desc, id: :desc) }
  scope :default_file_order, -> { reorder(arel_table[:created_at].desc, arel_table[:id].desc) }

  scope :by_placement, -> (placement_title) { order(created_at: :desc) }

  scope :created_by_current_user, Proc.new {
    if Folio::Current.user.present?
      where(created_by_folio_user_id: Folio::Current.user.id)
    else
      none
    end
  }

  scope :by_used, -> (used) do
    case used
    when true, "true"
      where(Folio::FilePlacement::Base.where(Folio::FilePlacement::Base.arel_table[:file_id].eq(arel_table[:id])).arel.exists)
    when false, "false"
      where(Folio::FilePlacement::Base.where(Folio::FilePlacement::Base.arel_table[:file_id].eq(arel_table[:id])).arel.exists.not)
    else
      none
    end
  end

  scope :by_file_name, -> (query) do
    by_file_name_for_search(sanitize_filename_for_search(query))
  end

  pg_search_scope :by_query_raw,
                  against: [:file_name_for_search, :headline, :description],
                  ignoring: :accents,
                  using: {
                    tsearch: { prefix: true }
                  }

  scope :by_query, -> (query) do
    return none if query.blank?

    sanitized = sanitize_filename_for_search(query)
    like = "%#{sanitize_sql_like(query.to_s)}%"

    # tsearch splits dotted filenames (e.g. "name.com_123.mp4") into ANDed terms
    # that never match the single `host` lexeme stored in the tsvector, so a raw
    # file_name substring match is needed as a fallback.
    where(id: by_query_raw(sanitized).reselect("folio_files.id"))
      .or(where("folio_files.file_name ILIKE ?", like))
      .or(where("folio_files.slug ILIKE ?", like))
      .or(where(id: tagged_with(query, wild: true, any: true).reselect("folio_files.id")))
  end

  pg_search_scope :by_file_name_for_search,
                  against: [:file_name_for_search],
                  ignoring: :accents,
                  using: {
                    tsearch: { prefix: true }
                  }

  pg_search_scope :by_placement,
                  associated_against: {
                    file_placements: [:placement_title],
                  },
                  ignoring: :accents,
                  using: {
                    tsearch: { prefix: true }
                  }

  pg_search_scope :by_author,
                  against: [:author],
                  ignoring: :accents,
                  using: {
                    tsearch: { prefix: true }
                  }

  before_validation :set_file_track_duration, if: :file_uid_changed?
  before_validation :set_video_file_dimensions, if: :file_uid_changed?
  before_save :set_file_name_for_search, if: :file_name_changed?
  before_destroy :check_usage_before_destroy
  after_commit :run_after_save_job, on: %i[create update]
  after_commit :process!, if: :attached_file_changed?
  after_destroy :destroy_attached_file
  after_destroy :dispatch_destroyed_message

  attr_accessor :dont_run_after_save_jobs

  aasm do
    state :unprocessed, initial: true, color: :yellow
    state :processing, color: :orange
    state READY_STATE, color: :green
    state :processing_failed, color: :red

    event :process do
      transitions from: :unprocessed, to: :processing
      transitions from: READY_STATE, to: :processing
      after do
        process_attached_file
        after_process
      end
    end

    event :processing_done do
      transitions from: :processing, to: READY_STATE
      transitions from: READY_STATE, to: READY_STATE
    end

    event :processing_failed do
      transitions from: :processing, to: :processing_failed
    end

    event :reprocess do
      transitions from: READY_STATE, to: :processing
    end

    event :retry_processing do
      transitions from: :processing_failed, to: :processing
    end
  end

  def self.correct_site(site)
    Rails.application.config.folio_shared_files_between_sites ? Folio::Current.main_site : site
  end


  def self.clonable_ignored_associations
    [:placements]
  end

  def title
    file_name
  end

  def file_extension
    if file_mime_type.include?("msword")
      file_name.include?("docx") ? :docx : :doc
    else
      Mime::Type.lookup(file_mime_type).symbol
    end
  end

  def to_h
    {
      thumb: thumbnailable? ? thumb(Folio::Console::FileSerializer::ADMIN_THUMBNAIL_SIZE).url : nil,
      file_size:,
      file_name:,
      type:,
      id:,
    }
  end

  def self.human_type
    "document"
  end

  def self.sanitize_filename_for_search(string)
    string.to_s.gsub("-", "{d}")
               .gsub("_", "{u}")
  end

  def run_after_save_job
    return if dont_run_after_save_jobs
    # updating placements
    return if ENV["SKIP_FOLIO_FILE_AFTER_SAVE_JOB"]
    return if Rails.env.test? && !Rails.application.config.try(:folio_testing_after_save_job)

    changed_attrs = saved_changes.slice("description", "alt", "headline")

    Folio::Files::AfterSaveJob.perform_later(self, changed_attrs)
  end

  def process_attached_file
    regenerate_thumbnails if try(:thumbnailable?)
    processing_done!
  end

  def destroy_attached_file
  end

  def after_process
    # override in main app if needed
  end

  def attached_file_changed?
    (saved_changes[:file_uid] || changes[:file_uid]).present?
  end

  def regenerate_thumbnails
    try(:admin_thumb, immediate: true)
    if try(:thumbnail_sizes).is_a?(Hash)
      thumbnail_sizes.keys.each { |t_key| file.thumb(t_key) }
    end
  end

  # Returns a path or URL suitable for ffprobe/ffmpeg.
  # For S3 storage with stored file: presigned URL (streams headers only, no full download).
  # For pending uploads (file= assigned but not yet saved) or local storage: file system path.
  def file_url_or_path
    if file_uid.present? && !Dragonfly.app.datastore.is_a?(Dragonfly::FileDataStore)
      file_presigned_url
    else
      file&.path.to_s
    end
  end

  def thumbnailable?
    false
  end

  def private?
    false
  end

  def source_payload(intent: :cacheable)
    cacheable = !private?

    {
      url: cacheable ? Folio::S3.cdn_url_rewrite(file.remote_url) : nil,
      mime_type: file_mime_type,
      cacheable:,
    }
  end

  def self.default_gravities_for_select
    DEFAULT_GRAVITIES.map do |gravity|
      [human_attribute_name("default_gravity/#{gravity}"), gravity]
    end
  end

  def self.react_taggable
    true
  end

  def self.sti_paths
    [
      Folio::Engine.root.join("app/models/folio/file"),
      Rails.root.join("app/models/**/file"),
    ]
  end

  def file_track_duration_in_seconds
    file_track_duration
  end

  def screenshot_time_in_ffmpeg_format
    # For videos under 10 seconds: use 1/4 duration
    # For videos 10+ seconds: use fixed 5 seconds (safe offset that works for most videos)
    # Default to 1 second if duration is unknown
    # Note: Use 5 seconds instead of 10 to avoid seeking beyond the end of short videos
    # (e.g., a 9.94s video stored as duration=10 would fail at -ss 10)
    screenshot_time = if file_track_duration.nil?
      1
    elsif file_track_duration <= 10
      [file_track_duration / 4.0, 0.5].max
    else
      5
    end

    seconds = screenshot_time.to_i
    # FFmpeg uses centiseconds (hundredths of a second), not milliseconds
    centiseconds = ((screenshot_time - seconds) * 100).to_i
    minutes = seconds / 60
    seconds -= minutes * 60
    hours = minutes / 60
    minutes -= hours * 60

    "#{hours.to_s.rjust(2, '0')}:#{minutes.to_s.rjust(2, '0')}:#{seconds.to_s.rjust(2, '0')}.#{centiseconds.to_s.rjust(2, '0')}"
  end

  # Counter-cache based — cheap, called per row in file lists; may be stale.
  # Overridable in host apps. Destroy paths use #live_indestructible_reason.
  def indestructible_reason
    return nil if file_placements_count == 0
    return nil if file_placements_count.nil?
    I18n.t("folio.file.cannot_destroy_file_with_placements")
  end

  # Accurate variant for destroy paths and the file detail — re-verifies the
  # placements message with a live query so a stale counter cannot block
  # deletion. Host-app reasons other than the placements message pass through.
  def live_indestructible_reason
    reason = indestructible_reason
    placements_message = I18n.t("folio.file.cannot_destroy_file_with_placements")
    return reason if reason.present? && reason != placements_message

    placements_message if file_placements.exists?
  end

  def file_list_count
    file_placements_count
  end

  def file_list_source
    if attribution_source.present?
      attribution_source
    elsif attribution_source_url.present?
      begin
        uri = URI.parse(attribution_source_url.gsub("www.", ""))

        if uri.host.present?
          uri.host.split(".", 2)[0]
        end
      rescue StandardError
      end
    end
  end

  # Combined credit string used for JSON-LD creditText, RSS media:credit, etc.
  # Joins author and attribution_source (deduplicated) and falls back to
  # file_list_source when both are blank.
  def credit_text
    [author.presence, attribution_source.presence].compact_blank.uniq.join(" / ").presence || file_list_source.presence
  end

  def to_label
    file_name.presence || self.class.model_name.human
  end

  def console_show_additional_buttons_props(controller:)
    []
  end

  def console_show_additional_fields
    fields = {}

    if respond_to?(:preview_duration) && respond_to?(:preview_duration=)
      fields[:preview_duration] = { as: :integer }
    end

    fields
  end

  def self.console_turbo_frame_id(modal: false, picker: false)
    base = "folio-console-file-#{model_name.route_key}"

    if modal
      "#{base}-index_for_modal"
    elsif picker
      "#{base}-index_for_picker"
    else
      "#{base}-index"
    end
  end

  def console_show_additional_preview_component
    # to be overriden in main_app should be needed
  end

  # Live visibility check: true if the file is used in at least one published
  # piece of content. Unwraps atoms to their parent record and uses the owner's
  # #published? (incl. published_at semantics). Licensing usage counts use
  # #calculate_published_usage_count below.
  # Atom parents are loaded one query each — the includes(:placement) below
  # does not cover the second hop.
  # Single-record use only — for collections build an SQL scope instead.
  def used_in_published_content?
    file_placements.includes(:placement).find_each(batch_size: 100) do |file_placement|
      owner = file_placement.placement
      owner = owner.placement if owner.is_a?(Folio::Atom::Base)
      next if owner.nil?
      return true if !owner.respond_to?(:published?) || owner.published?
    end

    false
  end

  # Licensing counts deduplicate owning records and inspect their raw published
  # column when present. Keep these semantics separate from the live visibility
  # check above, which uses the owner's #published? (incl. published_at).
  def calculate_published_usage_count
    Folio::File::PublishedUsageCounter.count(self)
  end

  def update_file_placements_counts!
    published_count = calculate_published_usage_count
    placements_count = file_placements.count

    updates = {}
    updates[:published_usage_count] = published_count if published_usage_count != published_count
    updates[:file_placements_count] = placements_count if file_placements_count != placements_count

    update_columns(updates) if updates.any?
  end

  # A purely numeric slug (e.g. derived from a file named "349444.jpg") would be
  # resolved by FriendlyId ahead of the file whose primary key equals that number
  # — friendly.find("349444") would return the slug owner instead of id 349444.
  # Force a neutral, non-numeric slug so the slug and id namespaces never overlap.
  # NOTE: must stay public — FriendlyId::Candidates calls it on the record.
  def normalize_friendly_id(value)
    normalized = super
    normalized.to_s.match?(/\A\d+\z/) ? neutral_slug : normalized
  end

  private
    def file_presigned_url(expires_in: 1.hour.to_i)
      s3_object_key = [dragonfly_s3_root_path, file_uid].compact_blank.join("/")
      s3_presigner.presigned_url(:get_object,
        bucket: s3_bucket,
        key: s3_object_key,
        expires_in: expires_in
      )
    end

    def slug_candidates
      # Prefer explicit slug or headline; fall back to a neutral identifier
      %i[slug headline neutral_slug]
    end

    def neutral_slug
      "#{Time.current.to_i}-#{SecureRandom.hex(5)}"
    end

    # Kept for backward compatibility if referenced elsewhere; not used in slug_candidates
    def hash_id_for_slug
      neutral_slug
    end

    def set_file_name_for_search
      self.file_name_for_search = self.class.sanitize_filename_for_search(file_name)
    end

    def check_usage_before_destroy
      throw(:abort) if live_indestructible_reason.present?
    end

    def set_file_track_duration
      if self.class.human_type == "video"
        # For video: handled together with dimensions in set_video_file_dimensions
        nil
      elsif self.class.human_type == "audio"
        self.file_track_duration = Folio::File::GetFileTrackDurationJob.perform_now(file_url_or_path, "audio")
        self.preview_track_duration_in_seconds = self.respond_to?(:preview_duration_in_seconds) ? preview_duration_in_seconds : 0
      end
    end

    def set_video_file_dimensions
      return unless self.class.human_type == "video"

      metadata = Folio::File::GetVideoMetadataJob.perform_now(file_url_or_path)

      self.file_width = metadata[:width]
      self.file_height = metadata[:height]
      self.file_track_duration = metadata[:duration]
      self.preview_track_duration_in_seconds = self.respond_to?(:preview_duration_in_seconds) ? preview_duration_in_seconds : 0
    end

    def validate_attribution_and_texts_if_needed
      # Skip validations for unused files (no placements)
      # This allows clearing metadata fields for EXIF re-extraction
      return if file_placements.empty?

      if Rails.application.config.folio_files_require_attribution
        if author_changed? ||
           attribution_source_changed? ||
           attribution_source_url_changed?
          if author.blank? && attribution_source.blank? && attribution_source_url.blank?
            errors.add(:author, :missing_file_attribution)
          end
        end
      end

      if Rails.application.config.folio_files_require_alt
        if self.class.human_type == "image" && alt_changed? && alt.blank?
          errors.add(:alt, :blank)
        end
      end

      if Rails.application.config.folio_files_require_description
        if description_changed? && description.blank?
          errors.add(:description, :blank)
        end
      end
    end

    def dispatch_destroyed_message
      message_bus_user_ids = Folio::User.where.not(console_url: nil)
                                        .where(console_url_updated_at: 1.hour.ago..)
                                        .pluck(:id)

      return if message_bus_user_ids.blank?

      MessageBus.publish Folio::MESSAGE_BUS_CHANNEL,
                         {
                           type: "Folio::File/destroyed",
                           data: { id: },
                         }.to_json,
                         user_ids: message_bus_user_ids
    end
end
