module Users
  class RegistrationsController < Devise::RegistrationsController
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
