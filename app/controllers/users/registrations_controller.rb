module Users
  class RegistrationsController < Devise::RegistrationsController
    def create
      if SiteSetting.human_verification_required? && !TurnstileVerifier.call(
        token: params["cf-turnstile-response"],
        remote_ip: request.remote_ip,
        hostname: request.host
      )
        build_resource(sign_up_params)
        resource.errors.add(:base, "Please verify that you’re human and try again")
        clean_up_passwords(resource)
        set_minimum_password_length
        render :new, status: :unprocessable_entity
        return
      end

      super
    end

    def destroy
      unless params.dig(:user, :delete_confirmation) == "DELETE"
        redirect_to edit_user_registration_path, alert: "Type DELETE to confirm account deletion."
        return
      end

      super
    end

    protected

    def after_update_path_for(_resource)
      library_path
    end
  end
end
