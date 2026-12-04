# frozen_string_literal: true

# Type for a `thumbnail_sizes` JSON column (models that do not YAML-serialize
# it, e.g. session attachments). JSON returns string keys, while thumbnail code
# reads symbol keys (`data[:uid]`, `data[:private]`), so hashes are read with
# indifferent access.
class Folio::Thumbnails::SizesJsonType < ActiveRecord::Type::Json
  def deserialize(value)
    deserialized = super
    deserialized.is_a?(Hash) ? deserialized.with_indifferent_access : deserialized
  end
end
