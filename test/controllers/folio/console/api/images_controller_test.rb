# frozen_string_literal: true

require "test_helper"

class Folio::Console::Api::ImagesControllerTest < Folio::Console::BaseControllerTest
  include ActiveJob::TestHelper

  test "update_file_thumbnail applies the crop to the sizes of the same ratio" do
    image = create(:folio_file_image, additional_data: { "generate_thumbnails_in_test" => true })

    # a 2:1 crop, a size 0.7 % off 2:1 (as retina sizes get after rounding), another ratio, an uncropped size
    sizes = %w[200x100# 300x149# 100x100# 200x]

    perform_enqueued_jobs do
      sizes.each { |size| image.thumb(size) }
    end

    perform_enqueued_jobs do
      post url_for([:update_file_thumbnail, :console, :api, image, format: :json]),
           params: { thumb_key: "200x100#", x: 0.25, y: 0 },
           as: :json
    end

    assert_response(:success)

    thumbnail_sizes = image.reload.thumbnail_sizes

    assert_equal [0.25, 0], thumbnail_sizes["200x100#"].values_at(:x, :y)
    assert_equal [0.25, 0], thumbnail_sizes["300x149#"].values_at(:x, :y)
    assert_equal [nil, nil], thumbnail_sizes["100x100#"].values_at(:x, :y)
    assert_equal [nil, nil], thumbnail_sizes["200x"].values_at(:x, :y)
  end
end
