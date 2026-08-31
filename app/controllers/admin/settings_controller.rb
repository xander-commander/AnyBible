module Admin
  class SettingsController < BaseController
    def show
      @settings = SiteSetting.current
    end

    def update
      settings = SiteSetting.current
      settings.update!(settings_params)
      state = settings.human_verification_required? ? "on" : "off"
      redirect_to admin_settings_path, notice: "Signup human verification is now #{state}."
    end

    private

    def settings_params
      params.require(:site_setting).permit(:human_verification_required)
    end
  end
end
