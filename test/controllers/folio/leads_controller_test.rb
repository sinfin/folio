# frozen_string_literal: true

require "test_helper"

class Folio::LeadsControllerTest < Folio::BaseControllerTest
  test "invalid html" do
    assert_difference("Folio::Lead.count", 0) do
      post url_for(Folio::Lead), params: {
        lead: {
          name: "foo",
        }
      }

      assert_redirected_to main_app.root_path
    end
  end

  test "valid html" do
    assert_difference("Folio::Lead.count", 1) do
      post url_for(Folio::Lead), params: {
        lead: {
          email: "foo@bar.baz",
          note: "foo",
        }
      }

      assert_redirected_to main_app.root_path
    end
  end

  test "invalid json" do
    post url_for([Folio::Lead, format: :json]), params: {
      lead: {
        name: "foo",
      }
    }
    assert_response(:success)
    assert response.parsed_body["data"]
    assert_equal false, response.parsed_body.dig("meta", "success")
  end

  test "valid json" do
    post url_for([Folio::Lead, format: :json]), params: {
      lead: {
        email: "foo@bar.baz",
        note: "foo",
      }
    }
    assert_response(:success)
    assert response.parsed_body["data"]
    assert_equal true, response.parsed_body.dig("meta", "success")
  end

  test "a failed captcha redirects back only to a referer from the same host" do
    controller = Folio::LeadsController.new

    controller.request = ActionDispatch::TestRequest.create("HTTP_HOST" => "www.example.com",
                                                            "HTTP_REFERER" => "http://www.example.com/contact")
    assert_equal "http://www.example.com/contact", controller.send(:turnstile_failure_redirect_path)

    controller.request = ActionDispatch::TestRequest.create("HTTP_HOST" => "www.example.com",
                                                            "HTTP_REFERER" => "http://example.com/https://www.example.com/")
    assert_equal "/", controller.send(:turnstile_failure_redirect_path)
  end
end
