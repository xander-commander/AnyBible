require "test_helper"

class AuthenticationRedirectsTest < ActionDispatch::IntegrationTest
  test "admin is redirected to the admin area after login" do
    post user_session_url, params: {
      user: { email: users(:admin).email, password: "password123" }
    }

    assert_redirected_to admin_root_url
  end

  test "regular user is redirected to their Bible library after login" do
    post user_session_url, params: {
      user: { email: users(:one).email, password: "password123" }
    }

    assert_redirected_to library_url
  end
end
