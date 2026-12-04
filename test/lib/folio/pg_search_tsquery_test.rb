# frozen_string_literal: true

require "test_helper"

class Folio::PgSearchTsqueryTest < ActiveSupport::TestCase
  test "query with characters folio_unaccent turns into an apostrophe or a backslash" do
    site = create_and_host_site
    page = create(:folio_page, site:, title: "Obraz 12 x 30")

    %w[ŉ ʹ ʻ ʼ ʽ ˈ ‛ ′ ＇ ＼].each do |character|
      assert_includes Folio::Page.by_query("12#{character}").to_a, page, character
    end

    assert_includes Folio::Page.by_query("12'").to_a, page
  end
end
