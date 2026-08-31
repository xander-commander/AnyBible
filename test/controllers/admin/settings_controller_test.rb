require "test_helper"

class Admin::SettingsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "administrator can turn signup human verification on and off" do
    sign_in users(:admin)

    get admin_settings_url
    assert_response :success
    assert_select ".setting-state", "OFF"
    assert_select "form[action='#{admin_settings_path}'] button", "Turn verification on"

    patch admin_settings_url, params: { site_setting: { human_verification_required: true } }
    assert_redirected_to admin_settings_url
    assert SiteSetting.human_verification_required?

    patch admin_settings_url, params: { site_setting: { human_verification_required: false } }
    assert_redirected_to admin_settings_url
    assert_not SiteSetting.human_verification_required?
  end

  test "ordinary users cannot change site settings" do
    sign_in users(:one)

    patch admin_settings_url, params: { site_setting: { human_verification_required: true } }

    assert_response :not_found
    assert_not SiteSetting.human_verification_required?
  end
end
