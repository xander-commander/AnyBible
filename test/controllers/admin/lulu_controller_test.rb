require "test_helper"

class Admin::LuluControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "ordinary user cannot access Lulu administration" do
    sign_in users(:one)
    get admin_lulu_url
    assert_response :not_found
  end

  test "administrator sees sandbox safety controls without exposing secrets" do
    sign_in users(:admin)
    get admin_lulu_url

    assert_response :success
    assert_select "nav[aria-label='Main navigation'] a.nav-current[href='#{admin_lulu_path}'][aria-current='page']", "Lulu API"
    assert_select ".lulu-safety-banner", /SANDBOX MODE/
    assert_select "button", { text: "Test Lulu connection", disabled: "disabled" }
    assert_select "select[name='bible_id'] option", text: /The Open Canon/
    assert_select "body", { text: /LULU_CLIENT_SECRET/, count: 0 }
  end

  test "unconfigured connection test fails safely" do
    sign_in users(:admin)
    post check_admin_lulu_url

    assert_redirected_to admin_lulu_url
    assert_equal "Lulu API credentials are not configured.", flash[:alert]
  end

  test "sandbox job requires selecting a Bible" do
    sign_in users(:admin)
    post demo_admin_lulu_url

    assert_redirected_to admin_lulu_url
    assert_equal "Choose a Bible before creating the sandbox job.", flash[:alert]
  end
end
