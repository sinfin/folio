# Change Log

All notable changes to this project will be documented in this file.

## [Unreleased]

### Added

- **Public assets**: Add opt-in `Folio::PublicAsset` records with dedicated
  storage and Console upload, search, preview, replacement, deletion, and
  copy-link controls. Original-file URLs remain stable across replacements and
  require cache revalidation. Management and navigation respect
  `folio_shared_files_between_sites`; audio/video previews preserve their origin
  and other uploads remain sandboxed.
- **AI suggestions in Redactor**: Support Redactor, advanced Redactor, and email
  Redactor inputs, including synchronizing accepted HTML with the editor.
- **AI settings and grouped fields**: Allow sites to control field/group
  settings visibility through `ai_setting_visible?` and let group controls
  restrict suggestions with `field_keys`.
- **AI form snapshots**: Add the field-specific
  `folio_ai_transform_form_snapshot(field_key:, snapshot:)` hook before context
  sanitization.
- **Atom insertion constraints**: Allow atom classes to opt out of new console insertion while keeping existing atoms editable. Collection fields can assign the first value not used by sibling atoms, hide sibling-used options, and stop insertion with a configured message when all allowed values are exhausted.
- **Atom form ordered multi-select**: Allow atom classes to configure virtual JSON-backed ordered multi-select fields, including conditional field visibility and remotely loaded options.
- **Tiptap node overlay context**: Tiptap inputs can opt into passing their current unsaved document content with node edit and save requests. The option is disabled by default.
- **Tiptap content rendering**: `Folio::Tiptap::ContentComponent` accepts an explicit `prose_mirror_node:` while retaining the original record as rendering context.
- **`Folio::File#used_in_published_content?`** — live check whether a file is used in at least one published piece of content (unwraps atoms to the parent record, respects owner `published?` incl. `published_at`). Intended for host apps that derive public visibility of standalone file pages from usage.
- **Console file usage list** now shows orphaned placements (owner deleted) with the option to remove them, plus a published/unpublished badge for each usage. The usage section is expanded when deletion is blocked.
- **`folio:files:recalculate_placement_counts`** and **`folio:files:report_videos_without_published_usage`** rake tasks.
- **Audio processing**: Process uploaded audio into playback-ready derivatives,
  extract metadata, waveform, and embedded artwork, and expose cacheable or
  signed playback sources with backward-compatible fallbacks.
- **Console private attachments**: `Folio::Console::PrivateAttachmentsFieldsComponent` accepts `title_input: false` to show filenames without editable title fields.
- **Console form layout component**: Add `Folio::Console::Form::LayoutComponent`
  for console forms with a header area, file picker column, and main content,
  replacing ad hoc `col-md-auto` picker layouts in page and dummy blog forms.
- **Input character counter**: Mask long displayed current counts automatically for numeric `character_counter` values, e.g. `150` derives a `999` display limit so `1000` and higher render as `*`. Pass `character_counter_auto_current_count_limit: false` to opt out.
- **Console icons**: Add the `lock_open_variant` icon.
- **Embed full-width iframes**: `Folio::Embed::BoxComponent` accepts `full_width_iframes: true` to let embedded iframes grow to the container width instead of stopping at their `width` attribute (560px for a URL-embedded YouTube video, 360px for Shorts). The default is `false`, so host apps opt in per site or per placement. The same option is accepted by `input as: :embed` and by `:embed` tiptap node attributes (where it may be a Proc resolved at render time) so console previews match the frontend.
- **CRA video previews**: Use encoded output metadata to display vertical videos in Console players and previews.
- **Console icons**: Add the `close_box` icon.
- **Special characters popup**: Support inserting characters into Redactor,
  advanced Redactor, and email Redactor inputs while synchronizing editor
  changes back to their source textareas.
- **Direct S3 multipart uploads**: Opt-in browser multipart uploads through
  Uppy for files above `folio_direct_s3_multipart_upload_min_file_size`
  (default 100 MB) when `folio_direct_s3_multipart_upload_enabled` is `true`
  (default `false`). Single `PUT` uploads stop at the S3 5 GB object limit.
  `Folio::UppyComponent` reads its default `max_file_size` from
  `folio_direct_s3_upload_max_file_size` (default 5 GB). The part, complete
  and abort endpoints accept only keys created by the current session.

### Changed

- **AI suggestion previews**: Render supported rich-text and list markup safely
  and use the same sanitized HTML when accepting a suggestion.
- **Console catalogue sorting**: Sort controls now cycle through ascending, descending, and back to the default order while preserving active filters.
- **Console AASM email modal**: State events with `email_modal: true` now open
  `Folio::Console::Aasm::EmailModalComponent` from the default console layout
  instead of raising unimplemented. `cell("folio/console/aasm/email_modal")` is
  removed; host apps that still render the cell must switch to the component.
  See `UPGRADING.md`.
- **AI pack configuration**: Move runtime configuration readers and provider
  helpers onto `Folio::Ai.config`, keeping `Folio::Ai.configure` as the setup
  API.

### Fixed

- **Captcha on sign-in**: `Folio::Users::SessionsController` validates Turnstile and reCAPTCHA before Devise reads the credentials, so a failed captcha neither signs in nor counts towards the account lock. `skip_before_action :validate_turnstile` and `:validate_recaptcha` keep working. Host apps that declare these validations again in their sessions controller need `prepend_before_action`; to change the response, override `respond_with_turnstile_failure` or `respond_with_recaptcha_failure`, which still run once the site and the locale are set up.

- **ViewComponent 4.21+**: Folio no longer sets `config.view_component.capture_compatibility_patch_enabled`. The option has done nothing since ViewComponent 4.0, and 4.21 raises `ViewComponent::UnknownConfigOptionError` for it at boot, so host apps could not update past 4.20. The bundled `view_component` is now 4.25.0.

- **Console file pagination**: The image and video indexes render a new `Folio::Console::Files::DisplayToggleComponent` in each pagination bar. They shared one instance, which ViewComponent 4.14+ refuses to render twice (`ViewComponent instances are single-use`). `Folio::Console::Ui::PagyComponent` accepts a component class as `options[:middle_component]` and builds it per render; an instance still works for a single render. The file controllers now put the class, not an instance, into `@pagy_options[:middle_component]`: a host app that renders that value itself must call `.new` on it.

- **WebP thumbnail storage options**: `Folio::RegenerateThumbWebpJob` and `Folio::GenerateMissingThumbWebpJob` now honor the image's `thumbnail_store_options` like `Folio::GenerateThumbnailJob`, so their WebP variants are stored under `path_base` with the given datastore options (e.g. private ACL headers) instead of at the default datastore path without them. When the options are `private`, these jobs also mark the thumbnail data private, so its URLs are signed. For thumbnail data stored without `gravity`, the WebP directory uses the image's current default gravity, which matches the thumbnail's directory unless the default gravity changed since the thumbnail was generated. All three jobs share `Folio::Thumbnails::Storage`; the `private` option is no longer passed to the datastore (the bundled S3 and file datastores ignored it).

- **Session attachment thumbnails after reload**: The JSON `thumbnail_sizes` column of session attachments is read with indifferent access (`Folio::Thumbnails::SizesJsonType`). Thumbnail code reads symbol keys, so after a reload `thumb` did not find stored thumbnails and queued them again, private thumbnail URLs were not signed, `Folio::DeleteThumbnailsJob` deleted nothing, and the WebP maintenance jobs skipped every size.

- **Console select fields**: Dismiss suggestions when clicking outside or moving focus away, and keep the list closed after Escape while suggestions finish loading.

- **S3 upload replacing a file**: `Folio::Api::S3Controller#after` replaces the file given by `existing_id` only when the current user can `:update` that file. Anyone allowed to upload (including the public with `folio_direct_s3_upload_allow_public`) could previously overwrite any file by id. Host apps that scope `Folio::Current.ability` for their own uploaders must apply that ability to `after` too.

- **File usage**: Allow child records to share a published parent's license in file pickers, validation and usage counts, including publication changes. Unsupported polymorphic parents report a configuration error.

- **File usage**: Count each published record once and allow file pickers to reuse files already attached to the edited record.

- **Direct S3 uploads of session attachments**: `Folio::S3::CreateFileJob` no longer raises `undefined method 'author'` after saving a `Folio::SessionAttachment::Base` record. The success broadcast now serializes session attachments with the new `Folio::Console::SessionAttachmentSerializer` (`attributes.id` is the `hash_id`, which the dropzone uses to destroy the record) instead of `Folio::Console::FileSerializer`. Previously the upload was reported to the browser as failed although the record was saved.
- **Date-time input picker selects no text**: Fast clicks on the time arrows or a double click on a day no longer select the digits or day numbers in the Tempus Dominus widget (`user-select: none` with the `-webkit-` prefix on the widget; Tempus Dominus sets it only for buttons).
- **Date-time input keeps the picker open while the time is adjusted**: With an empty input, the first click on an hour or minute control used to count as the first picked date, so the picker closed at once and the input got the current time shifted by one step. The picker now closes by the widget action Tempus Dominus actually runs (`picker.actions.do`): picking a day, today or clear closes it (also when the picked day was already selected, but not when min/max rejected the pick, and never for a day click with `multipleDates`); the time controls (arrows, hour/minute/second grids, AM/PM) keep it open. A change made outside the widget (typed or set by code) closes it as before, when the input is cleared, gets its first date or jumps by more than an hour, except while a press on the widget is in progress (mouse or touch), so a typed value followed by an arrow click or tap keeps it open. `display.keepOpen` and `display.inline` are honoured, and `unbind` restores the wrapped action and removes the listeners.
- A stale `file_placements_count` no longer blocks file deletion — the model destroy guard, console file detail and API destroy verify usage with a live query (`Folio::File#live_indestructible_reason`). File list views still use the cheap counter.
- FriendlyId slug history cleanup and CRA media cleanup on file destroy are now covered by tests (both behaviors already existed).
- **Password sign-ins are remembered**: `Folio::Users::SessionsController#create` now sets a remember cookie for every password sign-in, matching the `Folio::User#remember_me` default and OmniAuth/registration sign-ins. Devise's database strategy assigned `remember_me = false` for the missing param, so password sign-ins never got a remember cookie and only lasted until the browser closed. The default sign-in form has no `remember_me` input, so this is always-on: users stay signed in for `config.remember_for` (12 h) across browser restarts, and the 30-minute `timeout_in` idle timeout only applies once that cookie expires. To keep session-only sign-ins, override `Folio::User#remember_me` to return `false`, or render a `remember_me` checkbox in a host sign-in form (an explicit `remember_me=0` still opts out). The shared test helper `sign_out(user)` now performs the sign-out request first, so the remember cookie is forgotten like in a browser.
- **Embed HTML rendering**: Iframes pasted as raw HTML (e.g. a copied YouTube `<iframe>` embed code) now scale down using the aspect ratio derived from their `width`/`height` attributes, instead of keeping a fixed pixel size that overflowed and got clipped in narrower containers. They still stop at their attribute width in wider containers unless `full_width_iframes: true` is passed.
- **Multi picker fields "add embed"**: The add-embed button now resolves the multi picker and adds the row to its `f-nested-fields`, instead of taking the first `f-nested-fields` in the whole form. Previously the click silently added the embed row to an unrelated nested-fields collection whenever the form rendered another `folio_nested_fields` before the picker, so the button appeared to do nothing. The lookup falls back to the picker within the form because the source header holding the button is detached into `.f-c-tiptap-simple-form-wrap` and is then no longer a descendant of its own picker.
- **Console form saving loader**: Use a transparent spinner and keep console loaders light-only, ignoring OS dark mode.
- **Batch file download**: `Folio::File::BatchDownloadJob` requires `zip`
  itself instead of relying on the host app to load rubyzip. Without it the job
  failed with "uninitialized constant Zip" (the dummy app's test failed too). It
  uses the `create:` keyword, which rubyzip 2.4 and 3.x both accept.
- **Sidekiq web UI with sidekiq-cron 2**: Routes load `sidekiq/cron`, where the
  configuration read by the sidekiq-cron 2 web extension lives. Without it the
  cron page raised `NoMethodError` unless the host app's Gemfile loaded the gem.

### Security

- **activejob-unique instead of activejob-uniqueness**: Folio depends on
  `activejob-unique` 0.5.1+, the maintained fork of `activejob-uniqueness`
  (same `ActiveJob::Uniqueness` module, `unique` strategies and
  configuration). The original gem has had no release since 0.4.0 (12/2024)
  and caps `activejob` below 8.1, so host apps could not move to Rails 8.1,
  which gets security fixes until 10/2027 (Rails 8.0 support ended on
  7. 11. 2026). The fork also releases the right lock when Sidekiq deletes a
  job with a custom `lock_key` and replaces the deprecated
  `ActiveSupport::Configurable`. See `UPGRADING.md`.
- **rubyzip 3.x and sidekiq-cron 2.x allowed**: Folio accepts `rubyzip`
  `>= 2.4, < 4` and `sidekiq-cron` `>= 1.10.1, < 3`, so host apps can install
  rubyzip 3.4+ (fixes path traversal in `Zip::Entry#extract`, CVE-2026-85396)
  and sidekiq-cron 2.4+ (fixes reflected XSS on the cron page of the Sidekiq web
  UI, CVE-2025-67202). Folio does not force them; both are major upgrades of
  the host app, see `UPGRADING.md`.

## [7.7.2] - 2026-07-23

### Added
- **Nested fields**: `folio_nested_fields` now supports `hide_selected_value_for:` to hide values already selected in visible sibling rows. The media-source site rules form uses it for `site_id`, disables the add button when no site value remains, and newly added rules offer the next available site instead of duplicating an existing selection.
- **Tiptap default responsive preview**: the block editor can start in the mobile (responsive) preview when the host app sets the current user's `mobile_first` console preference. The value flows from `TiptapInput` through the Stimulus controller to the editor's initial responsive-preview state; the toolbar toggle still switches back and the manual choice is not persisted. Applies only to the block editor (rich-text fields have no responsive toggle).
- **Console collection selects**: Add `filterable: true` for local Select2 filtering over pre-rendered collection options and grouped selects, preserving existing `remote:` autocomplete behavior.
- **React ordered multi-select**: Support virtual ID-array fields with remote autocomplete and array hidden-input serialization.
- **React ordered multi-select**: Support local `collection:` options, including grouped options, for ordered relation pickers that should filter without remote autocomplete.
- **React ordered multi-select**: Support configurable item limits and scalar hidden-input serialization for single-value virtual fields.
- **Tiptap custom nodes**: Allow attributes configured with `hidden: true` to persist internal values through the console overlay without rendering visible controls.
- **Tiptap custom-node relation pickers**: Single relations declared with `class_name:` may now specify a no-argument `scope:`. The console picker applies it to both initial suggestions and search results, allowing nodes to exclude unsupported records from a large STI base class.
- **Tiptap custom-node overlay form fields**: Nodes may now set `form_fields_component:` to replace their overlay field layout with one host-application ViewComponent.
- **Tiptap block editor forms**: Accept per-field input and footer options, including an explicit read-only editor state. Read-only editors disable autosave, while footer options can hide save and other modification controls.
- **Tiptap node overlays**: Pass source editor metadata and optional caller-provided context with node edit and save requests, allowing overlay fields to be scoped to the editor that opened them.
- **`Folio::Site.additional_strong_params`**: the full list of params permitted in the site console form (`site_params`), defaulting to `additional_params`. Override it (e.g. `super + %i[…]`) to permit fields you render yourself — e.g. in a custom `console_form_tabs` tab — without them being auto-rendered in the settings tab.
- **Embed lazy loading**: `Folio::Embed::BoxComponent` accepts `lazy: false` to load immediately instead of waiting for intersection; the default remains `lazy: true`.


### Changed
- **Media-source usage constraints**: Current-site usage filtering now aggregates direct and atom placements once and batch-loads displayed file counts instead of running a usage query per file.
- **Possible future media-source counter refactor (not included)**: A synthetic benchmark measured the set-based query on PostgreSQL 16.14 with 300,000 files and 600,000 placements. With site-specific source rules on 10% of files, all request medians across five runs stayed below 2 seconds, including a deep usable page at 1.85 seconds with 0.97 seconds of SQL. With rules on 100% of files, the usable source/site-filtered request and deep usable page reached 2.35 and 2.38 seconds, although concurrent ordinary queries remained unaffected. If production resembles the 100% case, add a `folio_file_site_published_usage_counts` table with `file_id`, `site_id`, `published_usage_count`, timestamps, foreign keys, and a unique `(file_id, site_id)` index. Backfill it from deduplicated direct and atom usage grouped by parent record and site, then keep it synchronized for placement create/destroy/move, atom parent changes, parent publish/unpublish, parent site changes, and parent destruction. A design review must decide between synchronous updates and queued updates because stale queued counts could allow over-limit publication. Filtering and file-card rendering should join/preload the persisted counter while retaining `folio_files.published_usage_count` as the global fallback; add a reconciliation task and rerun the same 300,000-file HTTP benchmark before removing the dynamic SQL path.
- **Console private attachments**: Replace the Dropzone/S3Upload add flow with `Folio::UppyComponent`, preserving nested attachment ordering/destroy behavior and hiding move arrows in single-attachment mode.
- **Test parallelization**: Automatic Rails test runs now use at most 8 workers and begin above 100 loaded test methods. Set `TEST_MAX_WORKERS` or `TEST_PARALLELIZATION_THRESHOLD` to change those automatic defaults; setting either to `0` delegates that setting to Rails' default, while `PARALLEL_WORKERS` remains Rails' exact override.
- **Console image thumbnails**: Group crop thumbnails by aspect ratio with per-ratio crop editing.

### Fixed

- **Console sidebar**: Only highlight the most specific active sidebar link when multiple prefix matches apply, so nested console pages no longer mark parent links active too.
- **Console ancestry position buttons**: Refresh the same ancestry catalogue after moving rows when a page renders multiple ancestry catalogues, instead of replacing the moved catalogue with the first catalogue from the refreshed page.
- **Embed inputs**: Server validation messages now appear directly beneath the HTML/URL field, before the preview, rather than above its label.
- **Media-source usage constraints**: Usage counts include files placed through atoms, media-source rules are authoritative in the file console, and site-specific limits remain attached to the media source instead of being copied to files.
- **Media source site rules**: Persisted rules can now be removed and re-added for the same site in one edit without tripping uniqueness validation.
- **Console record lookup vs numeric slugs**: The console now resolves a numeric `:id` param by primary key first, falling back to FriendlyId only for genuine (non-numeric) slugs. Previously a record whose slug happened to equal another record's id (e.g. a file uploaded as `349444.jpg` gets slug `349444`, colliding with id `349444`) hijacked the lookup, so opening/selecting/editing that id returned the wrong record. `Folio::File` slugs are now also prevented from being purely numeric, so the slug and id namespaces never overlap.
- **Tiptap toolbar groups**: Only render custom node group dropdowns in the toolbar when the configured `node_groups` entry has `toolbar_slot`, so nodes with only `group` remain slash-menu grouped without appearing in the toolbar.
- **Console file search by filename**: `Folio::File.by_query` now matches a raw `file_name` substring in addition to full-text search. Filenames that look like hostnames (e.g. `name.com_123456.mp4`) are stored by PostgreSQL full-text search as a single `host` lexeme, while pg_search splits the query on dots and ANDs the resulting terms — so searching the whole filename never matched. Searching by filename in the console file/video list now finds the file.
- **Ordered multi-select**: Remote autocomplete now shows localized minimum-input guidance for short non-blank queries instead of a normal no-results state.
- **Uppy drag-and-drop**: Only the first active uploader handles window-level file drops, preventing duplicate uploads when a page renders multiple `Folio::UppyComponent` instances.
- **Ordered multi-select**: Handle text overflow gracefully - line clamp 2 and text-overflow: ellipsis
- **Embed loaders**: Explicitly use `border-box` sizing for loader pseudo-elements so the host page and standalone iframe retain the same spinner dimensions regardless of CSS resets.

## [7.7.1] - 2026-06-16

### Added

- **Tiptap form layouts** - custom node overlay forms now support `form_layout:` with `:aside_attachments` as the default, explicit `nil` for flat forms, and custom `rows` / `columns` layouts for arranging fields.
- **Tiptap nested nodes** — repeatable nested custom node rows with console overlay form components, virtual nested fields support, and a dummy card group example for testing.
- **Tiptap `url_json` fields** — node attribute configs can set `disable_label` to hide the link label field in the console URL picker while keeping the remaining URL controls available.
- **Tiptap color fields** — custom node structures can now declare `:color` attributes, rendered as color inputs in the console overlay and persisted as normalized `#rrggbb` values.

### Fixed

- **Console file picker**: Single file pickers now render placement validation messages and expose an invalid BEM modifier for styling the picker border.
- **Tiptap `url_json` fields**: `record_id` values are now normalized and persisted as integers, including nested nodes sanitized through Tiptap content.
- **Tiptap attachment fields**: Blank, zero, and invalid `file_id` values are ignored for single and multiple attachment attributes instead of persisting placeholder placements.
- **URL inputs**: `url_json` custom link controls now render before SimpleForm hints, including dynamically initialized URL inputs, so `.form-text` appears after the visible control. It also turns the button red when invalid.
- **Console atoms editor overlay clipping**: The atom-editing overlay (`.f-c-simple-form-with-atoms__overlay`, `position: fixed`) and its dismiss element are now rendered outside of the editor's scroll wrap. Previously they were nested inside `.f-c-simple-form-with-atoms__scroll`, which uses `overflow: hidden` in the horizontal layout — browsers that clip fixed-position descendants of overflow-hidden ancestors (observed in the wild on macOS Safari) cut the overlay to the scroll box, hiding its header with the Done/close buttons under the layout bars above (e.g. the "page is being edited" warning) and making the open atom impossible to save or close. Rendering the overlay as a direct child of the form root removes any clipping ancestor; no visual change in browsers that were not affected.
- **Console "page is being edited" warning**: The warning no longer lingers for users who already left and no longer requires a page reload to go away. Closing the tab or navigating away from the console now clears the user's `console_url` via `navigator.sendBeacon` on `pagehide` (new `console_url_clear` API endpoint; the clear is conditional server-side — it only applies when the stored `console_url` still matches the leaving page, so regular console navigation is unaffected; `pageshow` from back/forward cache re-pings to restore the lock). Previously the lock persisted until its 5 minute expiry, showing a false collision warning to other editors. Additionally, `console_url_ping` now responds with `other_user_at_url` and the warning bar's Stimulus controller removes the plain presence variant once the other user leaves — previously the server-rendered bar stayed visible until a full page reload even after the collision ended. Revision-based variants (takeover, outdated) are unaffected.
- **Console "page is being edited" presence heartbeat**: The presence ping now runs even when the editor is alone on the page. Previously the ping lived only inside the warning bar, which renders only once another user (or a conflicting revision) is already detected — so a lone editor never pinged and silently dropped out of the presence window after 5 minutes without a full page reload, leaving them invisible to anyone who opened the same record later. The heartbeat is extracted into a dedicated `Folio::Console::CurrentUsers::PresencePingComponent`, rendered on every console `edit`/`update` independently of the warning bar, and it re-pings on tab `visibilitychange` to refresh presence when returning to a backgrounded tab. The warning bar no longer pings itself; it reacts to the heartbeat's broadcast (`folio:console:presence-ping`) to remove the plain presence variant once the other user leaves. The heartbeat also asks the server for a rendered warning bar (`bar_html`) when another editor appears and injects it live, so the editor who opened the page first is warned without a page reload (previously they only found out on their next navigation). Presence is now tracked under a canonical record URL (the edit URL, exposed via `folio_console_presence_url` and the `folio-console-presence-url` meta) consistently across the server-side write, the heartbeat ping, the warning-bar lookup, and the `pagehide`/`pageshow` beacon — previously the edit page (`/…/edit`) and a form re-rendered after a failed update (`/…`) were tracked as different URLs, so two editors could still miss each other after a failed submit. The canonical URL is derived via `safe_url_for` and falls back to the request URL when the edit URL cannot be generated (e.g. a nested route whose parent id is not in scope, or a resource without an edit route), so presence degrades gracefully instead of raising on every edit/update of such a resource.
- **Console remote selects**: Match Select2 arrow and fade overlays to the disabled selection background so long values no longer show white patches.
- **Input character counter**: Count exact plain-text length including repeated internal spaces and trailing spaces.
- **Console validation box Tiptap focus**: Focus the visible Tiptap editor after scrolling to invalid Tiptap content and skip the hidden-input danger blink.
- **AI current form snapshots**: Keep full atom payloads under `record_class.atom_keys` instead of only atom `data` leaves, so host apps using direct atom attributes can build prompt context from unsaved atom-backed forms.
- **Console publishable inputs**: Treat open-ended `Folio::Publishable::Within` date ranges as restricted when the present start or end date excludes the current time, so future `published_from` values no longer render as active when `published_until` is blank.

## [7.7.0] - 2026-06-02

### Added

- [packwerk](https://github.com/Shopify/packwerk) for functionality packs - see [docs/packs.md](docs/packs.md)
- AI pack - text suggestions for inputs with `ai: true`, site and user per-field prompts - see [docs/ai.md](docs/ai.md)
- **Console sidebar `:separator` support**: Sites can now include `:separator` in `console_sidebar_prepended_links` (and `before_menu`/`before_site` variants) to insert visual dividers inside custom sidebar sections.
- **Console index filters `as: :date` support**: Filter definitions can now render a single date field, with optional `placeholder` and `prefix`, alongside the existing `:date_range` input.
- **`Folio::File.default_file_order` scope** — exposes the canonical newest-first ordering (`created_at DESC, id DESC`) used by console file listings and pickers, including a deterministic `id` tiebreaker for stable pagination.
- **MessageBus cross-page continuity**: any page can pass `?folio_mb_last_id=<id>` in its URL and `folio/message_bus.js` will subscribe from exactly that id (no bootstrap drop). Intended for flows that `POST` an action enqueueing a background job and then `redirect_to` another page that needs to receive the job's MessageBus updates — snapshot `window.Folio.MessageBus.lastId` before the redirect and append it as the URL param. The default behavior (no param → `lastId = -2` + bootstrap drop of the first message) is unchanged.

### Changed

- **Default file search results are sorted newest first** — search results in `Folio::Console::FileControllerBase#index` and `Folio::Console::Api::FileControllerBase#index_json` now apply `created_at DESC, id DESC` after `filter_by_params`, so the newest uploads appear first regardless of which filter combination is active.
- **`ImageObject` `creditText`**: now uses `Folio::File#credit_text`, deduplicating matching `author` / `attribution_source` (e.g. `"Reuters / Reuters"` → `"Reuters"`) and falling back to `file_list_source` when both are
  blank.
- **`stimulus_lightbox_item`**: when called with a `Folio::FilePlacement::Base`, the helper now respects placement-level overrides — caption uses `description_with_fallback` (placement description, then file description) and author uses `file.attribution_source` with fallback to `file.author`. Previously file-level metadata was used regardless of placement overrides, so a placement caption set by an editor was silently ignored by the lightbox while still being shown in the visible figcaption (rendered by `Folio::Console::Ui::ImageComponent` and downstream consumers via `description_with_fallback`). When called with a standalone `Folio::File` the behavior is unchanged. A new `author:` keyword argument was added symmetric to the existing `title:` — both take precedence over the defaults if you need to force specific values.

### Fixed

- **Console batch file editing during upload**: Saving the batch edit form while photos are still uploading or being persisted now asks for confirmation. `batch_update` only sees files that already have a DB id, so files still being uploaded to S3 (or not yet persisted by `Folio::S3::CreateFileJob`) were silently skipped from the bulk edit. `Folio::FileListComponent` tracks an `uploading` Stimulus value (driven by new `f-uppy:complete` / `f-uppy:cancel-all` events from `Folio::UppyComponent`) and tiles awaiting a DB id get a `.f-file-list-file--awaiting-id` class; `Folio::Console::Files::Batch::BarComponent#submitForm` shows a blocking `window.confirm` when either is present and clears it automatically once all uploads finish.
- **Console remote selects**: Select2 autocomplete now shows paginated blank-query options and localized minimum-input guidance for short non-blank queries instead of a normal no-results state.
- **Tiptap custom nodes**: Suppress empty `.f-tiptap-node` wrappers when a custom node component returns `render? == false`, preventing leftover spacing for hidden nodes.
- **Console flash autohide on server-rendered alerts**: `Folio::Console::Ui::FlashComponent` and `AlertComponent` now honor the `autohide` flag set on Rails flash (`flash: { notice: "...", autohide: true }`). The Stimulus controller `f-c-ui-alert` reads a new `autohide` value and closes the alert after 5s. Previously `autohide` was silently filtered out during the Cells → ViewComponent refactor and only the JS-side `Ui.Alert.create` honored it; flashes set by a controller `redirect_to` stayed visible until manually dismissed. JS `Ui.Alert.create` now delegates autohide to the same Stimulus controller (single code path).
- **Console revision view**: Atoms preview iframe scrolls again in audit/revision mode when the editor uses horizontal layout (`pointer-events: auto` on `.f-c-simple-form-with-atoms__iframe` under `.f-c-layout-body--with-audit`). The read-only preview inside the iframe is unchanged (`.f-c-atoms-previews--non-interactive`).
Left form column scrolls again in audit/revision mode (`pointer-events: auto` on `.f-c-simple-form-with-atoms__form-scroll`, with `pointer-events: none` re-applied on `.f-c-simple-form-with-atoms__form-container` to keep form fields non-interactive).
- **friendly_id**: `strip_and_downcase_slug` now only normalizes the slug on new records or when the slug column was explicitly changed. Legacy records with mixed-case slugs are no longer silently downcased on every save, which previously broke `friendly_id` lookups (case-sensitive) on cached client-side URLs after the first save.
- keep `index_for_picker` pagination links targeting the picker frame after uploads refresh pagy
- refresh CSRF headers before JS API requests
- console/layout/sidebar/search label overflow
- use white-space: normal in tiptap nodes

## [7.6.4] - 2026-04-28

### Added

- special characters popup used in console

### Fixed

- **autosave**: handle nils in `autosave_info_component`

## [7.6.3] - 2026-04-22

### Fixed

- **creditText in article JSON-LD image**: `structured_data_hash_for_cover` now accepts the original `Folio::File::Image` record instead of the thumb OpenStruct, enabling `author` and `attribution_source` to be propagated into the `ImageObject`. The `image` field in article structured data is now a proper `ImageObject` (with `@type`, `url`, `creditText`, `width`, `height`) instead of a plain URL string array.
- **Console Sass**: `folio/console/_variables.sass` defines `$shade-black-contrast` and `$shade-light-contrast` with `!default` (from `$black` / `$white`) so `folio/input/_phone.sass` compiles in the console stylesheet chain without host-app token files.

### Changed
 - user ENV variable `DONT_PING_CONSOLE=1` to disable console_url_bar pinging to api. Usefull for uninterupted, debugging.
 - after console user ping, Console bar appear if you  are editing same  object as other user.
 - refactored notifications on Folio::TipTap::Revisions conflicts

- **Console files batch form is updated**: When new file is de/selected or some of selected files gets update in background, batch form get XHR update. Such update was erasing already written values in form. This is now changed. On XHR refresh, all non blank values are sent and overrides values coming from files. Also number of unprocessed files are displayed. And processing state for each file.

## [7.6.2] - 2026-04-20

### Added

- **Embed: dual theme backgrounds**: `Folio::Embed::BoxComponent` accepts optional `light_mode_background_color` and `dark_mode_background_color` (both required to enable). The iframe URL passes `lightModeBackgroundColor` and `darkModeBackgroundColor` query params; the static embed page picks an initial color from `prefers-color-scheme` or from a host-driven update using a folioColorSchemeChange window event.
- **Form**: style intl-tel-input
- **UI**: style togglable_fields

## [7.6.1] - 2026-04-16

### Added
- **File search by CMS tags**: Top search bar now searches manually-added CMS keywords (tags) in addition to filename, headline, and description.

### Changed
- **Console files batch form**: On XHR refresh, all non-blank values are sent and override values from files. Number of unprocessed files is now displayed, along with processing state for each file.

### Fixed
- **File slug migration**: Guard `remove_index` against missing old slug index to prevent migration failure on databases restored from pg_dump.

## [7.6.0] - 2026-04-09
### Added
- **Unique index on file slugs**: Added unique index on `folio_files.slug` with deduplication + null backfill migration.
- remote scripts: optional `integrity` on script data (Subresource Integrity; sets `crossOrigin` when used)
- console file placements multi picker: `placement_attributes` to choose which placement fields are shown; title field with prefilled title and hints/placeholders hidden when appropriate; updated alt label i18n

### Changed
- **Folio::File slug generation**: Slugs now use a neutral `timestamp-hex` fallback (`Time.current`) instead of filename-derived candidates.
- **test factories**: Dummy-app-specific factories moved from `test/factories.rb` to `test/factories_dummy.rb`. Loaded by folio's test helper but excluded from host apps that use `Folio::Engine.root.join("test/factories")` in `FactoryBot.definition_file_paths`.

### Fixed

- **hyperlinks in tiptap editor**: Added autolink to config file to allow override
- **keep tags field editable**: after choosing a suggestion
- **autocomplete exact-match ordering**: all autocomplete endpoints now sort exact-title matches first so pressing Enter selects the expected option

## [7.5.1] - 2026-03-19

### Fixed

- **CRA reference_id uniqueness**: Added video ID to reference_id format (`{env}-{slug}-{id}-{s3_etag}-{generation}`) to prevent cross-contamination between videos with identical slugs
- **CRA encoding_generation race condition**: Added reload fallback in CreateMediaJob when encoding_generation is nil due to uncommitted transaction from S3::CreateFileJob
- **CRA MonitorProcessingJob orphan detection**: Added 10-minute threshold to orphan detection for videos with reference_id but no remote_id, preventing false positives on just-uploaded videos
- **Uniqueness validation on friendly_id slug**: Validate slug uniqueness only on new record or slug change to avoid issues with record saving
## [7.5.0] - 2026-03-19

### Added

- **CRA presigned S3 URLs**: Encoder no longer downloads video to local disk or uploads via SFTP. CRA fetches video directly from S3 via presigned URL (7-day expiry). Only the XML manifest is uploaded via SFTP.
- **Two-phase encoding**: When `encoder_processing_phases` > 1, CreateMediaJob submits two manifests with the same `refId` — SD first, then HD. Backward compatible: single-phase when `encoder_processing_phases` is nil/1.
- **Encoding progress tracking**: CheckProgressJob parses CRA `messages` array for per-phase milestones, extracts video duration, and estimates completion time. New processing states: `sd_processing → sd_processed → hd_processing → full_media_processed`.
- **Console encoding info component**: `EncodingInfoComponent` shows current encoding phase and progress percentage on video file detail page, with real-time updates via MessageBus.
- **S3 client and jobs**: `Folio::S3::Client` for presigned URL generation, `Folio::S3::CreateFileJob` for S3-based file creation, `Folio::File::GetVideoMetadataJob` for video metadata extraction.
- **Video thumbnail generation**: `GenerateThumbnailJob` reworked for reliable thumbnail generation from video files.

### Changed

- `ShowComponent` now exposes `aasmState` as a Stimulus value and reloads via Turbo on state transitions (encoding progress, file updates)
- `ShowComponent` layout: state badge moved to right side (`ms-auto`), encoding info rendered inline after state

- add `try` to `dont_run_after_save_jobs` to enable thumbnail generation for `private_attachments`

## [7.4.1] - 2026-03-11

### Fixed

- audited dropdown css layout
- tiptap link handling - close on confirm/delete, don't autofocus link popover input

## [7.4.0] - 2026-03-04

### Added

- add support YouTube shorts embeds links

### Fixed

- **Autocomplete performance**: Extended minimum query length guard to `select2`, `selectize`, and `react_select` actions in `AutocompletesController`. All autocomplete endpoints now reject queries shorter than 3 characters without hitting the database, preventing cascade PostgreSQL connection pool exhaustion. Completes the fix from 7.4.0 which only covered the `show` action.
- add change event handler for select inline edits
- prevent long filenames from overflowing dropdown
- S3 ping retry loop no longer runs infinitely after 10 failures — stops retrying, shows a non-blocking flash instead of a blocking `window.alert()`, and resets the loading state
- **Autocomplete performance**: Added minimum query length guard (`AUTOCOMPLETE_QUERY_MIN_LENGTH = 3`) to `AutocompletesController#show` — queries shorter than 3 characters no longer trigger expensive fulltext DB scans. Increased debounce delay in `f-input-autocomplete` Stimulus controller from 150ms to 500ms to reduce concurrent parallel requests during typing. Added combined GIN index `index_folio_files_on_by_label_query` on `folio_files` covering `(file_name_for_search, headline, description)` — resolves cascade PostgreSQL overload from unindexed fulltext scans.
- tiptap blank documents now get saved as nil - previously a doc with an empty paragraph was saved instead

## [7.3.0] - 2026-02-24

### Added

- allow override console catalogue sorting boundaries from main_app
- **TipTap attributes support**: Multiple Tiptap content fields via `has_folio_tiptap_content(fields: [...])`; console tabs to switch between attributes when using multiple fields (without locales). Revisions and autosave are per-attribute; selected attribute persisted in a cookie per record. Use `attribute_name` in `tiptap_config`, `latest_tiptap_revision`, and `has_tiptap_revision?` for a specific field.

### Changed

- **has_folio_tiptap? method**: Changed from class method to instance method (BREAKING: update all calls and test stubs). See [UPGRADING.md](UPGRADING.md#711-to-720) for migration details.
- console favicon via site `layout_console_favicon_path`

## [7.2.1] - 2026-02-12

### Added

- encoding generation tracking for media files — stale `CheckProgressJob`s are skipped when a newer encoding has started
- disable replace button with tooltip when a media file is still processing

### Fixed

- Uppy file uploads no longer lose preview data — use `setFileMeta` instead of mutating file properties directly, preventing premature uploads when previews are still loading
- S3 `BaseJob` now broadcasts an error to the frontend when the file is missing on S3 (instead of silently returning)
- safe navigation in S3 broadcast error methods to handle nil file

## [7.2.0] - 2026-02-05

### Added

- support for `video/x-m4v` files (mapped to `video/mp4` for browser compatibility)
- `has_folio_positionable?` class method to `Folio::Positionable` and `Folio::PositionableDescending` concerns
- `created_by_folio_user` relation to `Folio::File` and "my files" filter to console

### Fixed

- date_time input time format to match backend HH:mm -> H:mm
- position controls in paginated catalogues now work across page boundaries - items can be moved to adjacent pages and the view automatically scrolls to show the moved item
- fix youtube embed overflow
- removed tiptap editor min-height as it creates additional scroll field which hides the toolbar

### Changed

- *console ui* ajax and in place inputs - submit on blur and cancel on escape
- *input autocomplete* don't autoselect items, let Enter propagate

## [7.1.2] - 2026-01-12

### Added

- **Tiptap Node Paste Configuration**: Custom Tiptap nodes can now define a `paste` configuration in `tiptap_config` with a regex `pattern` and a `lambda` proc. When a user pastes text matching the pattern, the lambda is called to create a new node instance, which is automatically inserted into the editor. The paste detection runs before embed detection, allowing nodes to handle specific URL patterns or text formats.

### Changed

- bumped tiptap to `3.14.0`

### Fixed

- tiptap node drag&drop

## [7.1.1] - 2026-01-08

### Added

- atom file placements now delegate validation methods (`should_validate_file_placements_*_if_needed?`) to their placement, enabling placement-specific validation rules (e.g., stricter rules for published articles)
- `validation_box_html` to AASM api response based on `reload_form` param

## [7.1.0] - 2026-01-07

### Changed

- **TipTap Node Configuration**: Flattened `tiptap_config.toolbar` structure - `toolbar: { icon:, slot: }` → `icon:, toolbar_slot:` (BREAKING: update all node definitions)
- when user sign out, his `console_url` atribute is erased (so second user do not have, after page refresh, warnig bar at same page in console)

### Added

- **TipTap Node Groups**: Added `node_groups` config and `group` property for organizing nodes into dropdown menus in toolbar and slash command menu

## [7.0.0] - 2026-01-05

### Added

- **Console URL Rewriter**: Extract console URL tracking into `Folio::HasConsoleUrl` concern with configurable URL rewriting via `folio_rewriter_lambda_for_has_console_url` lambda, enabling multiple related URLs (e.g. `/homepages/future` and `/homepages/current`) to be treated as equivalent for concurrent editing detection
- **Embed System**: Complete rewrite of embed functionality with new input and display components. See [docs/embed.md](docs/embed.md) for details
- **Help Documents**: New feature for displaying Markdown documentation within the console interface. See [docs/help_documents.md](docs/help_documents.md) for details
- **TipTap Editor**: Complete rich text editing system with advanced features including collapsible pages, table cell rowspan/colspan, toolbar slots, and file picker integration. See [docs/tiptap.md](docs/tiptap.md) for details
- **Turbo Integration**: Added Turbo.js to console with Turbo frames for files index and modals, improved page transitions, and turbo frame loader component
- **Uppy File Uploader**: New file upload system replacing legacy upload components with drag-and-drop support, format hints, and message bus integration
- **Media Sources**: New `Folio::MediaSource` model and management system for media attribution with usage limits and automatic attribution field population
- added `rel` and `target` to allowed rich text attributes
- actions `destroy`, `discard` and `undiscard` are now by default collapsed in console index pages
- `Folio::ElevenLabs::TranscribeSubtitlesJob` for automatic subtitles transcription using ElevenLabs (disabled by default)
- default `devise_modules` moved to folio config, so each app can set their own set. Default are `%i[database_authenticatable recoverable rememberable trackable invitable timeoutable lockable]
- added option `Rails.application.config.folio_cookie_consent_configuration[:keep_attached_after_accept]` (default false). Set it `true` if app allways display link to open cookies settings.
- added `disabled_modifications` option to `form_footer`
- added `calendar_filter` icon
- added `thumbnail_configuration` to `Folio::File` to store crop data per-ratio, set via a new `Folio::Console::Files::Show::Thumbnails::CropEditComponent` and `update_thumbnails_crop` API
- added `Folio::File.correct_site(current_site)` return corect site for files depending on `Rails.application.config.folio_shared_files_between_sites`
- support for MOV (video/quicktime) files
- added troubleshooting documentation for parallel test hangs caused by stale database connections
- added TIFF file support for thumbnail generation
- added fallback image handling for missing or corrupted files
- added image dimension validation to `Folio::Thumbnails` concern
- thumbnail loading now restricted to console, tiptap editor, and unpublished previews
- `Folio::Console::Ui::StepsComponent` for step-by-step UI workflows
- pagination support for all remote selects with `ordered_for_folio_console_selects` scope
- `Folio::EnvFlags` module with startup warnings for configuration issues
- `Folio::Console::Files::ValidationBoxComponent` for file attribution validation UI

### Changed

- refactored thumbnail JavaScript to use native `fetch` API instead of jQuery
- updated default cache header TTL from 10s to 15s (`folio_cache_headers_default_ttl`)
- thumbnail generation now uses dynamic cache TTL (5-10 seconds) based on config
- removed broken `animated_gif_resize` processor (GIFs now converted to JPG)
- improved video screenshot time calculation to prevent seeking beyond video duration
- file list improvements: table view, batch actions, grid view for videos, improved checkbox clickability, and mobile table styling

- update rails to 8.0.1
- default console `update` for `format: :json` now returns a JSON with changes instead of an empty hash
- `Folio::Console::Ui::AjaxInputComponent` now expects API to return `{ name => new_value }` instead of `{ value: new_value }`
- redid input autocomplete without jQuery UI
- default console `show` action now redirects to `edit` - make sure you have your `show` actions explicitely defined on controllers and are not using `super`
- `Folio::File` now uses a `slug` instead of `hash_id`
- Cells -> ViewComponents refactoring:
  - Folio::Console::Form::HeaderCell -> Folio::Console::Form::HeaderComponent
  - Folio::PublishableHintCell -> Folio::Publishable::HintComponent
- generalized tiptap_config.use_as_single_image_in_toolbar -> tiptap_config.toolbar with icon and slot names

### Fixed

- file_list/file_component info-file-name doesn't break on long names
- instagram embeds from url loading with small width
- fixed file handle leak in thumbnail generation job
- fixed Dragonfly image analyser to handle misnamed files (e.g., WebP files with .jpg extension)
- fixed dimension validation to only run when file is assigned
- fixed video screenshot generation to prevent seeking beyond video duration
- normalized x.com URLs to twitter.com for embed widget compatibility
- set text/plain content type for robots.txt responses

## [6.5.1] - 2025-06-18

### Added

- support for custom submit label in `form_footer`
- support for auto-hiding server-rendered flash messages
- `Rails.application.config.folio_photo_archive_enabled` to enable photo archive feature
- added photo archive filtering for image files
- added information display in file modal for photos imported from photo archive

### Fixed

- hiding settings in `form_footer`
- fix merges form using `form_footer` component instead of outdated cell
- handle `HtmlAutoFormat` with `Folio::HtmlSanitization` - add missing attributes on redactor init when only the `f-c-html-auto-format` class remained
- overriden `friendly_id` to use persisted values so that we don't form invalid URLs in console forms

## [6.5.0] - 2025-06-09

### Added

- HTML sanitization of all string/json values using `Folio::HtmlSanitization::Model` concern included on `ApplicationRecord`

## [6.4.1] - 2025-06-09

### Added

- `bottom_html_api_url` to files, used for new `HasSubtitlesFormComponent`

### Changed

- `cstypo` to use U+00A0 instead of nbsp entity, allowing us to remove `html_safe`

## [6.4.0] - 2025-05-15

### Added

- `timeoutable` to `Folio::User` ; session will expire after 30 minutes of inactivity
- `lockable` to `Folio::User` - lock user for 15 minutes after 5 unsuccessful attempts
- password complexity validation to `Folio::User` - allow 8-128 characters, must include special/lower/upper/number if shorter than 48 characters
- recaptcha to users/session/new

### Changed

- whitelist strong params instead of blacklisting - use `folio_using_traco_aware_param_names` for traco-translatable columns, use `additional_*_params` (i.e. `additional_user_params` ) to add more column names to the whitelist
- updated `session_store` config with `expire_after` / `secure` / `httponly` / `same_site`
- use Devise `paranoid` to avoid enumeration

## [6.3.2] - 2025-05-15

### Added
- `Folio::File::Video::HasSubtitles` concern to Video files
- `Rails.application.config.folio_files_video_enabled_subtitle_languages` to set subtitle languages
- `Folio::OpenAi::TranscribeSubtitlesJob` for automatic subtitles transcription using OpenAI Whisper (disabled by default)

- `file_modal_additional_fields` method to files for custom fields in console file modal

### Changed
- use `only_path: true` for file sidebar links when `folio_shared_files_between_sites`
- allow hiding settings and 'share preview' in  `form_footer`

## [6.3.1] - 2025-04-24

### Added
- `set_cache_control_headers` to set `Cache-Control` headers for unpublished records
- console "CurrentUser" controller allowing users to change their e-mail and password

### Changed
- console `preview_url_for` - now defined in `Folio::Console::PreviewUrlFor` and expandable via `Rails.application.config.folio_console_preview_url_for_procs`
- added `:preview` to the console actions default - hide it if URL is not available

### Fixed
- `react_ordered_multiselect` can now show button to fix required field
- setting of `auth_site_id` caching wrong site in `Folio::Current`
- double rendering (devise and Folio) in `require_no_athentication`, when user is signed in

## Removed
- `Folio::Current` override of `reset`

## [6.3.0] - 2025-04-03

### Changed
- changed `Folio::ContentTemplate` to be scoped per-site and allowed site admins to manage them

### Added
- added `folio:content_templates:idp_migrate_to_per_site` rake task to migrate existing content templates to per-site
- added `folio:content_templates:remove_siteless` rake task to remove siteless content templates
- added `upload` icon
- added `active` column to `Folio::EmailTemplate` and possibility to disable specific email templates
- added `Folio::Captcha::HasRecaptchaValidation` concern, used it in `Folio::Users::InvitationsController`

## [6.2.5] - 2025-03-26

### Added
- `:absolute_urls` option to URL inputs
- `f-c-r-ordered-multiselect-app:add-entry` event listener to react ordered multi select
- `Rails.application.config.folio_dragonfly_cwebp_quality` to set webp conversion quality, change default to 90

### Changed
- only broadcast `file_update` message bus message to users currently in console
- pass `message_bus_client_id` during s3 upload and use it to target message bus messages

### Removed
- presigned URLs from serializers

## [6.2.4] - 2025-03-18

### Added
- `:scope_name` option to `folio_console_links_mapping` config

## [6.1.2] - 2025-02-18

### Added
- added support for multi-locale `title` attributes in `Folio::AttributeType`

### Changed
- reverted order of loading email templates in `folio:email_templates:idp_seed` task.
  First App, then Folio. This allows overrinding Folio templates in app.

## [6.1.1] - 2025-02-18

### Added
- `text_or_edit_link` in `Folio::Console::CatalogueCell` returns text or link according to ability

### Changed
- updated legacy audited usage on User, SiteUserLink and Address

## [6.1.0] - 2025-02-07

### Changed
- automatically sort nested collection by position if possible in in `Folio::NestedFieldsComponent`
- audited now uses a `Folio::Audited::Audit` with a custom `folio_data` jsonb column used to store data about atoms, attachments and other relations

## [6.0.5] - 2025-02-03

### Added

- tooltip for disabled action

### Changed

- only pass preview token if unpublished in console index actions

## [6.0.4] - 2025-01-13

### Fixed

- fixed clonable config for model Page

## [6.0.3] - 2025-01-08

### Added

- added `RecordBar` component to ui, hook onto atom errors

### Fixed

- fixed simple form with atoms submission when atom form is open

## [6.0.2] - 2025-01-06

- added `Folio::Console::Clonable` concern together with `Folio::Clonable::Cloner` to allow cloning of records

## [6.0.1] - 2024-12-11

### Changed

- changed react lazyloading from `react-lazyload` to native `loading="lazy"`

## 2024-11-20
### Removed
- removed `current_site` helpers - use `Folio::Current.site` everywhere!
- removed `Folio.current_site` - use `Folio::Current.site`
- removed `Folio.main_site` - use `Folio::Current.main_site`
- removed `Folio.site_for_mailers` - use `Folio::Current.site_for_mailers`
- removed `Folio.enabled_site_for_crossdomain_devise` - use `Folio::Current.enabled_site_for_crossdomain_devise`
- removed `Folio.site_for_crossdomain_devise` - use `Folio::Current.site_for_crossdomain_devise`
- removed `current_user` usage - use `Folio::Current.user` everywhere!

## 2024-08-29
### Added
- added `VALID_SITE_TYPES` to atoms allowing to filter by `Folio::Current.site` class

## 2024-07-24
### Changed
- changed `adaptive-title-font-size` to `font-size-adaptive`, added a `fs-adaptive` class name and `adaptive_font_size_class_name` method to `Folio::ApplicationComponent`
### Removed
- removed `folio/mixins/_adaptive_title_font_size.sass`

## 2024-06-28
### Removed
- removed `Rails.application.config.folio_console_ability_lambda`. Use `app/overrides/models/folio/ability_override.rb` in your project instead.
- removed obsolete `Rails.application.config.folio_site_validate_belongs_to_namespace`
### Changed
- changed how sites in tests work. Folio expects your project to have a `ApplicationName::Site` class and `Rails.application.folio_site_default_test_factory` set.

## 2024-06-21
### Added
  - added `Rails.application.config.folio_console_add_locale_to_preview_links` to be used when your app routes are scoped with `scope "/:locale", locale: /#{I18n.available_locales.join('|')}/`

## 2024-03-20
### Changed
  - changed how leads work - set `Rails.application.config.folio_leads_from_component_class_name` to enable them - use `"Folio::Leads::FormComponent"` or your own

## 2024-02-15
### Added
  - added aliased action `:do_anything` (same as `:manage`), into Folio::Ability.
  - added `user.currently_allowed_actions_with(subject, ability_class = nil)`

## 2024-02-15
### Added
- added `Folio::TogglableFieldsComponent`

## 2024-02-08
### Added
- added `folio_nested_fields` using `Folio::NestedFieldsComponent` - use it instead of `cocoon`

## 2024-01-25
### Changed
- removed `private_attachments` and `private_attachments_fields` partials, use `Folio::Console::PrivateAttachmentsFieldsComponent` instead!

## 2023-12-X
### Changed
- authorization to console is done through user login, not account.
### Removed
- Folio::Account after merging into Folio::User (done in migration)

## 2023-12-14
### Changed
- changed `folio/lightbox` - now works via stimulus, using `stimulus_lightbox` and `stimulus_lightbox_item` helpers

## 2023-11-24
### Changed
- ignore `Rails.application.config.folio_site_is_a_singleton` and handle one site application as multisite with one (and main) site
### Removed
- Folio::Subscribable concern

## 2023-11-06
### Changed
- updated `folio-bootstrap-5` to 5.3 - make sure to update your `_custom_bootstrap.sass` based on the one in folio dummy app
- make sure to check your e-mail templates / mailer previews, styles may break

## 2023-10-02
### Changed
- atom and molecule generator now generates components by default - to use cells, pass the `-cell` option
- renamed `cell_options` to `atom_options` in `render_atoms` and `render_atoms_in_molecules`

## 2023-09-27
### Added
- added `render_view_component` to `Folio::ApplicationCell`
- added `Folio::Console::Ui::BooleanToggleComponent`
### Removed
- removed `Folio::Console::BooleanToggleCell` - replace your `folio/console/boolean_toggle` cell calls with `Folio::Console::Ui::BooleanToggleComponent`

## 2023-07-28
### Changed
- version 4.0!

## 2023-07-25
### Changed
- renamed `new_url` to `new_path_name` in index header and new_button

## 2023-05-02
### Changed
- removed `react_picker` and added `file_picker_for_*`

## 2023-04-26
### Added
- added `preview_token` functionality to `Folio::Publishable` concern, added `preview_token` param to pages - add `preview_token` column to your publishable models!

## 2023-04-24
### Changed
- renamed `Folio::Image` to `Folio::File::Image` and `Folio::Document` to `Folio::File::Document`
### Removed
- removed legacy `Folio::ImageHelper`

## 2023-04-21
### Added
- added `Rails.application.config.folio_users_after_impersonate_path_proc` which uses `folio_users_after_impersonate_path` by default
### Removed
- removed `folio/console/tagsinput` cell, use `as: :tags` simple form input instead

## 2023-03-15
### Added
- added `Folio::HasRoles` and used it for `Folio::Account`
### Changed
- use cancancan `accessible_by` in console index actions

## 2023-03-06
### Changed
- moved s3 signer controller out of console
- moved javascript files around

```
folio/console/_flash     -> folio/console/flash
folio/console/_api       -> folio/api
folio/console/_s3-upload -> folio/s3_upload
folio/_message-bus       -> folio/message_bus
```

- started to refactor `Folio::DropzoneCell` to work with direct s3 uploads - needs some styling still

## 2023-02-17
### Added
- added `folio_users_non_get_referrer_rewrite_proc` config to enable rewriting post/patch referrer paths (such as `/orders/confirm`) to relevant get paths (such as `/orders/edit`)

## 2023-02-07
### Changed
- use `:terser` as the default `js_compressor`, remove `Folio::SelectiveUglifier`

## 2023-01-31
### Changed
- `force_correct_path` now ignores get params by default
- dropped the obsolete `preview` actions from controllers and templates

## 2023-01-24
### Changed
- updated omniauth gems and switched to `omniauth-twitter2` - update your ENV accordingly

## 2023-01-18
### Changed
- changed `folio_pages_translations` config to `folio_pages_locales` and updated logic

## 2023-01-13
### Added
- added overridable `acquire_orphan_records!` to `Folio::User`. Use it to acquire relevant records based on the session id before it gets changed by Warden.

## 2023-01-10
### Added
- added `Folio::FilePlacement::OgImage` to default file plcaement types, add `Folio::HasAttachments` and update fallback og:image
- added `copyright_info_source` to `Folio::Site`

## 2023-01-06
### Changed
- reinvite `Folio::User` when signing in using an e-mail of an user with a pending invitation

## 2022-12-20
### Added
- added `splittable_by_attribute` to atoms
- added `source_site` relation to users

## 2022-12-13
### Added
- added `Folio::CacheMethods`

## 2022-12-01
### Added
- added console notifications when editing/updating the same path as a different account (using `console_path` on `Folio::Account`)

## 2022-11-28
### Added
- added `Folio::PerSiteSingleton` and update console to use the locale of `Folio::Current.site`

## 2022-11-14
### Changed
- changed accounts to use `roles` array instead of a `role` string - update abilities in projects if needed!

## 2022-11-03
### Added
- added `default_gravity` to `Folio::File`

## 2022-09-23
### Changed
- refactored console site form - added tab configuration to `Folio::Current.site.console_form_tabs` for easier extending in `main_app`

## 2022-07-19
### Changed
- refactored simple form inputs - check your js/coffee code (especially console) for manual input functionality and update accordingly

## 2022-07-01
### Changed
- gem dependency changed to `s.add_dependency "acts-as-taggable-on", "~> 9.0"` (allowing usage of ActiveRecord 6.1.4 and above)
- version bump to `0.2.0`

## 2022-06-27
### Added
- added `Rails.application.config.folio_users_after_impersonate_path`

## 2022-05-16
### Added
- added `folio:scaffold` generator

## 2022-05-09
### Added
- added `Rails.application.config.folio_console_react_modal_types`

## 2022-05-02
### Changed
- converted email templates generator to `folio:email_templates:idp_seed` rake task

## 2022-05-02
### Changed
- use `:invitable` instead of `:registerable` for folio users
- changed `Rails.application.config.folio_users_registerable` -> `Rails.application.config.folio_users_publicly_invitable`

## 2022-04-25
### Changed
- updated photoswipe and `folio/lightbox` - remove `folio/photoswipe` cell calls

## 2022-04-14
### Removed
- removed `data_for_search` column from atoms

## 2022-03-25
### Changed
- update `folio_console_sidebar_*` config syntax to use hashes with `{ links: [] }`

## 2022-03-24
### Added
- added `Rails.application.config.folio_site_is_a_singleton` and `Folio::Site` STI support

## 2022-03-21
### Added
- added `Folio::ConsoleNote` model and `Folio::HasConsoleNotes` concern

## 2022-02-21
### Added
- added `self.default_atom_values` to atoms

## 2022-02-04
### Added
- added `Rails.application.config.folio_console_ability_lambda` for easier console ability tweaks

## 2022-02-04
### Changed
- added sidekiq web to folio routes, hidden behind an `authenticate` lambda - remove it from application routes!

## 2022-01-31
### Added
- added `through` support for `folio_console_controller_for`

## 2022-01-31
### Changed
- changed the syntax of `FORM_LAYOUT` for atoms - use nested rows/columns hashes

## 2022-01-20
### Changed
- changed api files controllers to use direct s3 upload
- added `file_mime_type` for `Folio::File`, whilst keeping `mime_type` column so that there's not a 500 during deployment - create a per-project migration removing it

## 2022-01-11
### Changed
- changed console flash javascript - upgrade all your JS code using flash (grep `window.FolioConsole.flash` and replace via the new methods defined in `app/assets/javascripts/folio/console/_flash.es6`)

## 2021-12-14
### Changed
- changed `Folio::DragonflyFormatValidation` to not use dragonfly `validates_property` as it tends to ping the image when not needed - make sure you assign mime_type attributes in `before_validation` instead of `before_save` from now on!

## 2021-11-19
### Added
- added `title` to content templates

## 2021-11-18
### Added
- added `email_modal` option handler in state cell - see wiki for more information

## 2021-10-22
### Added
- added `Folio::FriendlyIdForTraco` concern
- added `Folio::HasAncestrySlugForTraco` concern

## 2021-10-21
### Added
- added "collection_actions" to catalogue, See wiki for more information

## 2021-10-20
### Added
- added easy CSV exports via `csv: true` on `folio_console_controller_for`. See CSV wiki for more information.

## 2021-10-13
### Added
- added automatic sortable arrows to catalogue based on klass `sort_by_*` scopes

## 2021-10-07
### Added
- added `private` thumbnails, add `thumbnail_sizes` to session attachments

## 2021-09-09
### Added
- added search generator and UI

## 2021-08-20
### Added
- added `VALID_PLACEMENT_TYPES` to atoms, validate placement method

## 2021-08-09
### Added
- added `phone` to `Folio::User`

## 2021-08-03
### Changed
- updated rails to 6.1.4

## 2021-07-16
### Added
- added Folio::HasAncestrySlug concern

## 2021-06-23
### Added
- added development s3 fetching via DRAGONFLY_PRODUCTION_S3_URL_BASE in ENV
### Changed
- changed folio/thumbnails to update image-to-be-thumbnailed with `started_generating_at` to avoid creating duplicate generate jobs

## 2021-06-11
### Added
- added Folio::HasSanitizedFields concern

## 2021-06-02
### Added
- added header message to Site

## 2021-04-22
### Added
- added UI generator, refactor dummy assets usage
- added assets generator
### Changed
- added plenty of prepared_atom templates

## 2021-04-21
### Added
- added `Folio::Mailchimp::Api` helper class
- added subscribable associtation to newsletter subscriptions & `Folio::HasNewsletterSubscription` concern
### Changed
- mark `Folio::Subscribable` as deprecated

## 2020-03-09
### Added
- added `folio:console:catalogue` generator

## 2020-03-03
### Added
- added `react_ordered_multiselect` for has_many through relations with positionable

## 2020-02-24
### Removed
- removed `Folio::Atom::Text` and `Folio::Atom::Title`
### Added
- added folio:prepared_atom generator
- started creating/updating `config/locales/atom.LOCALE.yml` for atom model names in generators

## 2020-02-23
### Added
- added users and addresses
- added custom devise views for user

## 2020-02-17
### Added
- added `url` type to atom structure

## 2020-02-11
### Added
- added `redactor: :perex` and `folio_pages_perex_richtext` configuration

## 2020-02-09
### Added
- added transportable functionality - download to yaml/override from yaml

## 2020-02-04
### Removed
- removed ahoy

## 2020-12-09
### Added
- [email templates](https://github.com/sinfin/folio/wiki/Email-templates)

## 2020-12-03
### Added
- private attachments api controller
- private attachments single_dropzone cell
- private_attachment method to catalogue

## 2020-12-02
### Added
- respect `:modal` option on AASM events

## 2020-11-25
### Changed
- updated `:date` and `:datetime` atoms to store the value as a date/datettime instead of a string

## 2020-11-16
### Changed
- updated console cell styles import - add `@import '../../../../cells/folio/console/**/*'` to `app/assets/stylesheets/folio/console/_main_app.sass`

## 2020-11-05
### Added
- added `FORM_LAYOUT` to atoms

## 2020-10-06
### Changed
- updated lead form cell - changed from `folio/lead_form` to `folio/leads/form` and `.folio-lead-form` to `.folio-leads-form`

## 2020-09-21
### Added
- added session attachment model and views

## 2020-09-16
### Added
- added ancestry support to catalogue via `ancestry: true` option

## 2020-09-01
### Removed
- removed `:page` pseudo relation from menu items and updated to_label accordingly
- removed menu items STI

## 2020-08-26
### Changed
- updated bootstrap to 4.5.2

## 2020-08-18
### Changed
- changed rubocop and guard configuration, see `install_generator.rb` for proper gems and templates for guard/rubocop configs

## 2020-08-05
### Added
- extended remote collection select input to accept a hash with scope names `remote: { scope: :my_scope, order_scope: :my_order_scope }`

## 2020-08-04
### Added
- added table style and config for `show_for`

## 2020-08-03
### Removed
- removed `index_show_for`

### Added
- added `catalogue` instead

## 2020-07-22
### Removed
- removed `turbo_mode` from `Site`
- removed `non_turbo.js`

## 2020-05-06
### Added
- added `folio:pg_search_index_migration` generator
- added `folio_unaccent` – immutable & indexable version of unaccent function

## 2019-08-06
### Added
- added `Folio::DownloadsController` and `download_path`
- added `Folio::HasHashId` concern
- added `hash_id` to folio files

## 2019-06-21
### Added
- added `Folio::Console::Api::BaseController`
- added `fast_jsonapi` gem

### Removed
- removed `active_model_serializers` gem

### Changed
- moved location controller to api namespace, update your decorators!
- updated image & document routes

## 2019-05-24
### Added
- added `email_from`, `system_email` and `system_email_copy` to `Site`

## 2019-05-15
### Added
- `Folio::Subscribable` concern
- `Folio::Mailchimp::SubscribeJob`

### Removed
- `folio:export:newsletter` rake task

## 2019-05-02
### Added
- added `public?` class method to `Page` to disable access to homepage and such via pages controller

## 2019-05-02
### Added
- added email richtext via `premailer-rails`

## 2019-04-26
### Added
- `Folio::Audited` version control concern
- `folio_pages_audited` to application config (enables version control for `Folio::Page`)

## 2019-04-18
### Added
- added `devise_invitable` for `Folio::Account`

## 2019-04-17
### Added
- added `autosize: true` option to text inputs (uses JS to autosize the textarea)

## 2019-04-11
### Removed
- removed `current_admin` helper, use `current_account` instead

## 2019-04-05
### Added
- image sitemap concern enabled by default for `Folio::Node`
- automatic file metadata tagging with `exiftool`

## 2019-04-02
### Removed
- Removed obsolete `console_tooltip` helper.

## 2019-03-07
### Added
- `folio_by_scopes_for` to `Folio::Filterable`

### Changed
- console index filters

## 2019-03-04
### Changed
- split `Folio::HasAtoms` to `Folio::HasAtoms::Basic` for single-locale `:atoms` and `Folio::HasAtoms::Localized` for multiple locales (`:cs_atoms`, `:en_atoms`, ...)

## 2019-02-20
### Added
- `Folio::PrivateAttachment` model and `Folio::HasPrivateAttachments` concern

## 2019-02-19
### Added
- `folio_console_sidebar_prepended_link_class_names`, `folio_console_sidebar_appended_link_class_names` and `folio_console_sidebar_runner_up_link_class_names` to application config

## 2019-02-15
### Changed
- Translations are not enabled by default, set `Rails.application.config.folio_pages_translations = true` to enable.
- Pages ancestry is not enabled by default, set `Rails.application.config.folio_pages_ancestry = true` to enable.
- Renamed `folio_nodes` to `folio_pages`, change the STI default to `Folio::Page`.
- Page slugs now must be unique, no scoping.

### Removed
- Removed `Folio::Node`, `Folio::Category` and `Folio::NodeTranslation`.
- Removed `content` from `Folio::Page`.
- Removed `nested_page_path` helper, use `url_for` instead.

## 2019-02-04
### Changed
- Changed simple_form bootstrap 4 config - check forms and add `$enable-validation-icons: false` to sass variables, remove `flex-row` and use `col-auto` instead.

## 2019-01-30
### Changed
- Changed autocomplete syntax to simply `autocomplete: true` or `autocomplete: ['a', 'b']` on string inputs.

## 2019-01-30
### Removed
- Removed default `by_query` scope from `Folio::Filterable` - use custom `PgSearch` instead!

### Changed
- Changed atoms `STRUCTURE[:model]` to use class names (strings), not actual classes.
- Changed redactor fields syntax - dont use redactor class, use `as: :redactor` instead.

## 2019-01-29
### Added
- Added autocomplete input `f.input :field, as: :autocomplete, collection: ['foo', 'bar']`

### Changed
- Changed datetime fields to use date picker by default, removed `date_picker` input.

## 2019-01-28
### Added
- Added `folio_console_dashboard_redirect` config

### Changed
- Changed `folio/console/tagsinput` usage. See source.
- Dropped rails-assets source from Gemfile, using bower for photoswipe.

## 2019-01-22
### Added
- Lazyload functionality, better image helpers - `image_from`, `lazy_image` and `lazy_image_from`.
- Redactor defined links plugin.

## 2019-01-21
### Changed
- Switched to `pagy` from `kaminari` - to update, modify custom controllers (views are shown automatically):
```ruby
@results = Model.all.page(params[:page].to_i || 1)
# change to
@pagy, @results = pagy(Model.all)
```

## 2019-01-14
### Changed
- Changed `bootstrap/` to `folio-bootstrap-4/scss/` in `app/assets/stylesheets/_custom_bootstrap.sass`
- Changed `filter` in `Folio::Filterable` to `filter_by_params`

## 2019-01-09
### Changed
- Changed `Node.translate` and `NodeTranslation.translate` to return `nil` for missing locale (instead of the original).

## 2019-01-04
### Added
- Added `date_picker` simple form input

## 2018-12-20
### Added
- Added `folio_console_locale` config key, fixed missing translations

## 2018-12-19
### Changed
- Changed `FolioCell` to `Folio::ApplicationCell` and `Folio::ConsoleCell`

## 2018-12-18
### Changed
- Changed `exceptions_app` workflow. Errors are no longer displayed by Folio. Projects should have their own `ErrorsController` which includes `Folio::ErrorsControllerBase` to run the error pages in the `main_app` context.

## 2018-11-19
### Added
- Added `app/assets/stylesheets/folio/console/_main_app.sass`.

## 2018-11-19
### Changed
- Changed `Lead` - `skip_email_validation?` to public

## 2018-11-11
### Added
- Added image `alt` and document `title` fields.

### Changed
- Changed `Atom` structure, see `app/models/folio/atom/base.rb`
  - To migrate the models, you can use the following script. Note that you might have to update views as well!
  ```
    for file in $( find app/models/**/atom/ -type f -name *.rb ); do
      sed -i 's|documents: :single|document: true|g' $file
      sed -i 's|documents: :multi|documents: true|g' $file
      sed -i 's|images: :single|cover: true|g' $file
      sed -i 's|images: :multi|images: true|g' $file
      sed -i 's|def cell_name|def self.cell_name|g' $file
    done
  ```
  If there were `documents: :single` atoms (now `document: true`), run `rake folio:upgrade:atom_document_placements` as well

- Changed console react helpers:
  - Changed `react_image_select(f)` -> `react_picker(f, :cover_placement)`
  - Changed `react_images_select(f)` -> `react_picker(f, :image_placements)`
  - Changed `react_document_select(f, multi: false)` -> `react_picker(f, :document_placement, file_type: 'Folio::File::Document')`
  - Changed `react_document_select(f, multi: true)` -> `react_picker(f, :document_placements, file_type: 'Folio::File::Document')`

## 2018-11-09
### Added
- Added proper `traco` support with `Rails.application.config.folio_using_traco`
- Added `folio:traco` generator

## 2018-11-08
### Added
- Added support for `traco`-translated atoms and nodes.
- Added `with_flag` simple form wrapper.

## 2018-11-06
### Added
- Added reCAPTCHA for leads enabled by setting `ENV['RECAPTCHA_SITE_KEY']` and `ENV['RECAPTCHA_SECRET_KEY']`

## 2018-11-01
### Added
- FilePlacement STI
- HasAttachments `has_one_document_placement`
### Removed
- cookie consent

## 2018-10-12
### Added
- Page caching via `actionpack-page_caching`

## 2018-10-02
### Changed
- `:file` dragonfly by default, add `DEV_S3_DRAGONFLY` flag

## 2018-09-14
### Changed
- added `turbo_mode` to `Site` - splitting JS files into `application.js` and `non_turbo.js` is advised
- changed `resources` -> `resource` for `Site` in console

## 2018-09-14
### Removed
- removed `Thumbnails` concern from `Document`

## 2018-09-13
### Changed
- forms utilize the `form_footer` helper
- `Folio::Atom::Text` has `content: :redactor`

## 2018-09-10
### Removed
- removed `Site.current` and make it use `Folio::Singleton`
- removed `Site` relations from `Node` and `Visit`
- removed `Site.scheme` and `Site.url`

## 2018-09-03
### Changed
- added `required: true` to `belongs_to :placement` of `Folio::Atom::Base`
