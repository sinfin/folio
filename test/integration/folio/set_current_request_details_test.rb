# frozen_string_literal: true

require "test_helper"

class Folio::SetCurrentRequestDetailsTest < ActionDispatch::IntegrationTest
  test "a non-hash user param does not break setting up the current request" do
    create_and_host_site

    get main_app.root_path, params: { user: "foo" }
    assert_response(:ok)
  end
end
