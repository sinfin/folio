# frozen_string_literal: true

module Folio::Captcha::HasRecaptchaValidation
  extend ActiveSupport::Concern

  private
    def recaptcha_enabled?
      ENV["RECAPTCHA_SITE_KEY"] && !Rails.env.test?
    end

    def validate_recaptcha
      return unless recaptcha_enabled?

      # FIXME: just a quick fix,this should be implemented differently, invalid recaptcha should render model with error
      respond_with_recaptcha_failure unless recaptcha_passed?
    end

    # Google accepts a token only once, so the result is kept for the request.
    def recaptcha_passed?
      return @recaptcha_passed if defined?(@recaptcha_passed)

      @recaptcha_passed = verify_recaptcha
    end

    def respond_with_recaptcha_failure
      respond_to do |format|
        format.html {
          redirect_to recaptcha_failure_redirect_path, flash: { alert: t("folio.captcha.failure") }
        }
        format.json { render json: { error: t("folio.captcha.failure") }, status: :unprocessable_entity }
      end
    end

    def recaptcha_failure_redirect_path
      "/"
    end

    # disable default flash error
    def recaptcha_flash_supported?
      false
    end
end
