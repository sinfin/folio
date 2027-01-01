# frozen_string_literal: true

module Folio::Captcha::HasTurnstileValidation
  extend ActiveSupport::Concern

  CLOUDFLARE_CHALLENGE_URL = "https://challenges.cloudflare.com/turnstile/v0/siteverify"

  included do
    before_action :validate_turnstile, only: [:create], if: :turnstile_enabled?
  end

  private
    def turnstile_enabled?
      ENV["CLOUDFLARE_TURNSTILE_SITE_KEY"] && !Rails.env.test?
    end

    def validate_turnstile
      respond_with_turnstile_failure unless turnstile_passed?
    end

    # Cloudflare accepts a token only once, so the result is kept for the request.
    def turnstile_passed?
      return @turnstile_passed if defined?(@turnstile_passed)

      @turnstile_passed = verify_turnstile(params["cf-turnstile-response"])
    end

    def verify_turnstile(token)
      return false if token.blank?

      uri = URI.parse(CLOUDFLARE_CHALLENGE_URL)
      response = Net::HTTP.post_form(uri, secret: ENV["CLOUDFLARE_TURNSTILE_SECRET_KEY"], response: token)

      JSON.parse(response.body)["success"].present?
    end

    def turnstile_failure_redirect_path
      "/"
    end

    def respond_with_turnstile_failure
      respond_to do |format|
        format.html {
          redirect_to turnstile_failure_redirect_path, flash: { alert: t("folio.captcha.failure") }
        }
        format.json { render json: { error: t("folio.captcha.failure") }, status: :unprocessable_entity }
      end
    end
end
