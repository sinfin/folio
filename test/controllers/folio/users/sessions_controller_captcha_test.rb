# frozen_string_literal: true

require "test_helper"

# Apart from sessions_controller_test.rb, which host apps load and run against
# their own controller: whether they validate the captcha is up to them.
class Folio::Users::SessionsControllerCaptchaTest < ActionDispatch::IntegrationTest
  PASSWORD = "Complex@Password.123"
  TOKEN = { "cf-turnstile-response" => "token" }

  def setup
    @site = create_and_host_site(attributes: { locale: "en", locales: %w[en cs] })
    @params = { email: "email@email.email", password: PASSWORD }
    @user = create(:folio_user, @params)
  end

  test "create signs nobody in without a passed Turnstile check" do
    assert_no_difference("@user.reload.sign_in_count") do
      with_turnstile(passed: false) do
        [{}, TOKEN].each do |token|
          post main_app.user_session_path, params: { user: @params, **token }
          assert_redirected_to main_app.new_user_session_path
        end
      end
    end

    assert_nil cookies["remember_user_token"].presence
  end

  test "create does not count a wrong password without a passed Turnstile check" do
    with_turnstile(passed: false) do
      post main_app.user_session_path, params: { user: @params.merge(password: "wrong") }
    end

    assert_equal 0, @user.reload.failed_attempts
  end

  test "create reports a failed Turnstile check in the language of the site" do
    # The locale of the previous request stays set in the process.
    I18n.with_locale(:cs) do
      with_turnstile(passed: false) { post main_app.user_session_path, params: { user: @params } }
    end

    assert_equal I18n.t("folio.captcha.failure", locale: :en), flash[:alert]
  end

  test "create signs in with a passed Turnstile check, verifying the single-use token once" do
    assert_difference("@user.reload.sign_in_count", 1) do
      verification = with_turnstile(passed: true) do
        post main_app.user_session_path, params: { user: @params, **TOKEN }
      end

      assert_requested verification, times: 1
    end

    assert_redirected_to controller.after_sign_in_path_for(@user)
  end

  test "create counts a wrong password after a passed Turnstile check" do
    with_turnstile(passed: true) do
      post main_app.user_session_path, params: { user: @params.merge(password: "wrong"), **TOKEN }
    end

    assert_equal 1, @user.reload.failed_attempts
  end

  test "ajax create signs nobody in without a passed Turnstile check" do
    assert_no_difference("@user.reload.sign_in_count") do
      with_turnstile(passed: false) do
        post main_app.user_session_path(format: :json), params: { user: @params, **TOKEN }
      end
    end

    assert_response(:unprocessable_entity)
  end

  test "ajax create signs in with a passed Turnstile check" do
    assert_difference("@user.reload.sign_in_count", 1) do
      with_turnstile(passed: true) do
        post main_app.user_session_path(format: :json), params: { user: @params, **TOKEN }
      end
    end

    assert_response(:ok)
  end

  test "create signs nobody in without a passed reCAPTCHA" do
    assert_no_difference("@user.reload.sign_in_count") do
      with_recaptcha(passed: false) { post main_app.user_session_path, params: { user: @params } }
    end

    assert_redirected_to main_app.new_user_session_path
  end

  test "create signs in with a passed reCAPTCHA" do
    assert_difference("@user.reload.sign_in_count", 1) do
      with_recaptcha(passed: true) { post main_app.user_session_path, params: { user: @params } }
    end
  end

  test "create signs in and verifies nothing when the host app skips the validation" do
    without_validation(:validate_turnstile) do
      [{}, TOKEN].each do |token|
        assert_difference("@user.reload.sign_in_count", 1) do
          verification = with_turnstile(passed: false) do
            post main_app.user_session_path, params: { user: @params, **token }
          end

          assert_not_requested verification
        end

        assert_redirected_to controller.after_sign_in_path_for(@user)
        sign_out @user
      end
    end
  end

  test "create reports a failed Turnstile check when the host app declares the validation again" do
    with_host_callbacks(-> { before_action :validate_turnstile, only: :create, if: :turnstile_enabled? }) do
      with_turnstile(passed: false) { post main_app.user_session_path, params: { user: @params, **TOKEN } }
    end

    assert_redirected_to main_app.new_user_session_path
    assert_equal I18n.t("folio.captcha.failure", locale: :en), flash[:alert]
  end

  test "create on another site than the crossdomain one signs in only with a passed Turnstile check" do
    on_other_site_with_crossdomain do
      assert_no_difference("@user.reload.sign_in_count") do
        with_turnstile(passed: false) { post main_app.user_session_path, params: { user: @params, **TOKEN } }
      end

      assert_difference("@user.reload.sign_in_count", 1) do
        with_turnstile(passed: true) { post main_app.user_session_path, params: { user: @params, **TOKEN } }
      end
    end
  end

  test "create on another site than the crossdomain one signs in when the host app skips the validation" do
    on_other_site_with_crossdomain do
      without_validation(:validate_turnstile) do
        assert_difference("@user.reload.sign_in_count", 1) do
          with_turnstile(passed: false) { post main_app.user_session_path, params: { user: @params } }
        end
      end
    end
  end

  private
    def on_other_site_with_crossdomain(&block)
      @user.update!(superadmin: true, auth_site: @site)
      other_site = create_site(force: true)

      Rails.application.config.stub(:folio_crossdomain_devise, true) do
        Folio::Current.stub(:site_for_crossdomain_devise, @site) do
          host_site other_site
          block.call
        end
      end
    end

    def with_turnstile(passed:, &block)
      request = stub_request(:post, Folio::Captcha::HasTurnstileValidation::CLOUDFLARE_CHALLENGE_URL)
                .to_return(body: { success: passed }.to_json)
      with_captcha_env("CLOUDFLARE_TURNSTILE_SITE_KEY", &block)
      request
    end

    def with_recaptcha(passed:, &block)
      Recaptcha::Verify.stub(:skip?, passed) do
        with_captcha_env("RECAPTCHA_SITE_KEY", &block)
      end
    end

    def without_validation(name, &block)
      with_host_callbacks(-> { skip_before_action name, only: :create }, &block)
    end

    # Callbacks a host app sets in its controller.
    def with_host_callbacks(declaration)
      host_controller = Dummy::Folio::Users::SessionsController
      callbacks = host_controller._process_action_callbacks
      host_controller.class_exec(&declaration)
      yield
    ensure
      host_controller._process_action_callbacks = callbacks
    end

    # Captcha is off in the test environment.
    def with_captcha_env(key, &block)
      previous = ENV[key]
      ENV[key] = "site-key"
      Rails.env.stub(:test?, false, &block)
    ensure
      ENV[key] = previous
    end
end
