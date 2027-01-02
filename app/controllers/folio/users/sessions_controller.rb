# frozen_string_literal: true

class Folio::Users::SessionsController < Devise::SessionsController
  include Folio::Users::DeviseControllerBase
  include Folio::Captcha::HasTurnstileValidation
  include Folio::Captcha::HasRecaptchaValidation

  # The captcha has to be known before Devise allows signing in from the params:
  # from then on, the first lookup of the current user does so. That happens in
  # `set_up_current_from_request`. The response to a failed captcha waits for
  # `respond_with_captcha_failure`, when the site and the locale are set up.
  prepend_before_action :validate_recaptcha, only: :create
  prepend_before_action :validate_turnstile, only: :create, if: :turnstile_enabled?

  # Must run before `require_no_authentication`, which already authenticates
  # from params through `set_up_current_from_request`.
  prepend_before_action :default_remember_me_param, only: :create

  before_action :respond_with_captcha_failure, only: :create

  protect_from_forgery prepend: true

  def destroy
    if Folio::Current.user
      if Rails.application.config.folio_crossdomain_devise || Rails.application.config.folio_users_sign_out_everywhere
        Folio::Current.user.sign_out_everywhere!
      end

      Folio::Current.user.clear_console_url!
    end

    super
  end

  def new
    sign_out(:user) if current_user

    self.resource = resource_class.new(sign_in_params)
    self.resource.email = session[:user_email] if session[:user_email].present?
    clean_up_passwords(resource)
    session.delete(:user_email)
    yield resource if block_given?
    respond_with(resource, serialize_options(resource))
  end

  def create
    if invited_user?
      render plain: invitation_controller.process("create")
    else
      respond_to do |format|
        format.html do
          exception_message = try_to_authenticate_resource

          if resource
            set_flash_message!(:notice, :signed_in)
            sign_in(resource_name, resource)

            yield resource if block_given?
            respond_with resource, location: after_sign_in_path_for(resource)
          else
            session[:user_email] = params[:user][:email]
            redirect_to main_app.new_user_session_path, flash: { alert: exception_message }
          end
        end

        format.json do
          store_sign_in_location
          exception_message = try_to_authenticate_resource

          if resource
            sign_in(resource_name, resource)

            @force_flash = true
            set_flash_message!(:notice, :signed_in)
            render json: { data: { url: after_sign_in_path_for(resource) } }, status: 200
          else
            errors = [{ status: 401, title: "Unauthorized", detail: exception_message }]
            cell_flash = ActionDispatch::Flash::FlashHash.new
            cell_flash[:alert] = exception_message

            html = cell("folio/devise/sessions/new",
                        resource: resource || Folio::User.new(email: params[:user][:email]),
                        resource_name: :user,
                        modal: true,
                        flash: cell_flash,
                        modal_non_get_request: params[:modal_non_get_request].present?).show

            render json: { errors:, data: html }, status: 401
          end
        end
      end
    end
  end

  def get_failure_flash_message(warden_exception_or_user)
    if warden_exception_or_user.is_a?(Hash)
      if warden_exception_or_user[:message].nil?
        I18n.t("folio.devise.sessions.create.invalid")
      elsif warden_exception_or_user[:message] == :unconfirmed
        unconfirmed_flash_message
      else
        I18n.t("devise.failure.#{warden_exception_or_user[:message]}", default: unconfirmed_flash_message)
      end
    else
      I18n.t("devise.failure.invalid", authentication_keys: resource_class.authentication_keys.join(", "))
    end
  end

  def unconfirmed_flash_message
    link = ActionController::Base.helpers.link_to(I18n.t("folio.devise.confirmations.new.header"),
                                                  main_app.new_user_confirmation_path(email: params[:user] && params[:user][:email]))

    msg = I18n.t("devise.failure.unconfirmed")

    "#{msg} #{link}"
  end

  def require_no_authentication
    safe_set_up_current_from_request

    result = handle_crossdomain_devise

    if result && result.action == :noop
      if Folio::Current.user && !request.format.json?
        set_flash_message!(:notice, :signed_in)
        redirect_to after_sign_in_path_for(Folio::Current.user)
        after_sign_in
      else
        super
      end
    end
  end

  def invited_user?
    Rails.application.config.folio_users_publicly_invitable &&
    params[:user] &&
    params[:user][:email].present? &&
    email_belongs_to_invited_pending_user?(params[:user][:email])
  end

  def invitation_controller
    controller = self.class.to_s.gsub("Sessions", "Invitations").constantize.new
    controller.request = request
    controller.response = response
    controller
  end

  def try_to_authenticate_resource
    warden_exception_or_user = catch :warden do
      self.resource = warden.authenticate!(auth_options)
    end

    return nil if resource

    get_failure_flash_message(warden_exception_or_user)
  end

  def store_sign_in_location
    if request.referrer
      if params[:modal_non_get_request].blank?
        store_location_for(:user, request.referrer)
      elsif path = Rails.application.config.folio_users_non_get_referrer_rewrite_proc.call(request.referrer)
        store_location_for(:user, path)
      else
        store_location_for(:user, main_app.send(Rails.application.config.folio_users_after_sign_in_path))
      end
    else
      store_location_for(:user, main_app.send(Rails.application.config.folio_users_after_sign_in_path))
    end
  end

  def turnstile_failure_redirect_path
    new_user_session_path
  end

  def recaptcha_failure_redirect_path
    new_user_session_path
  end

  private
    def validate_turnstile
      fail_captcha(:turnstile) unless turnstile_passed?
    end

    def validate_recaptcha
      return if @failed_captcha || !recaptcha_enabled?

      fail_captcha(:recaptcha) unless verify_recaptcha
    end

    # A host app that declares a validation again with `before_action` moves it
    # behind Devise and the late response, so it has to respond by itself.
    def fail_captcha(captcha)
      @failed_captcha = captcha
      respond_with_captcha_failure if request.env["devise.allow_params_authentication"]
    end

    def allow_params_authentication!
      super unless @failed_captcha
    end

    def respond_with_captcha_failure
      case @failed_captcha
      when :turnstile then respond_with_turnstile_failure
      when :recaptcha then respond_with_recaptcha_failure
      end
    end

    # Devise's database strategy assigns `remember_me = false` whenever the
    # form sends no `remember_me` param, so `Folio::User#remember_me`
    # defaulting to "1" never applies to a password sign-in. Remember unless
    # the form opted out explicitly.
    def default_remember_me_param
      user_params = request.params["user"]
      return unless user_params.is_a?(Hash)

      user_params["remember_me"] = "1" unless user_params.key?("remember_me")
    end
end
