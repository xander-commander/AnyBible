class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [ :legal_agreement ])
    devise_parameter_sanitizer.permit(:account_update, keys: [ :full_name ])
  end

  def after_sign_in_path_for(resource)
    return super unless resource.is_a?(User)

    resource.admin? ? admin_root_path : library_path
  end

  def after_sign_up_path_for(resource)
    resource.is_a?(User) ? library_path : super
  end
end
