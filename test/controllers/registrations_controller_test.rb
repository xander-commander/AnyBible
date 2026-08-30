require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "signed-in reader can open and update their profile" do
    user = users(:one)
    sign_in user

    get edit_user_registration_url

    assert_response :success
    assert_select "h1", "Profile"
    assert_select "a.nav-current[href='#{edit_user_registration_path}'][aria-current='page']", "Profile"
    assert_select "input[name='user[full_name]']"
    assert_select "input[name='user[current_password]']"
    assert_select "input[name='user[delete_confirmation]']"

    patch user_registration_url, params: {
      user: {
        full_name: "Alex Reader",
        email: user.email,
        current_password: "password123"
      }
    }

    assert_redirected_to library_url
    assert_equal "Alex Reader", user.reload.full_name
    assert_equal "Alex Reader", user.display_name
  end

  test "account deletion requires typed confirmation" do
    user = users(:one)
    sign_in user

    assert_no_difference("User.count") do
      delete user_registration_url, params: { user: { delete_confirmation: "delete" } }
    end

    assert_redirected_to edit_user_registration_url
    assert_equal "Type DELETE to confirm account deletion.", flash[:alert]
  end

  test "account can be deleted after exact typed confirmation" do
    sign_in users(:two)

    assert_difference("User.count", -1) do
      delete user_registration_url, params: { user: { delete_confirmation: "DELETE" } }
    end

    assert_redirected_to root_url
  end

  test "signup requires and records legal acceptance then opens library" do
    assert_difference("User.count") do
      post user_registration_url, params: {
        user: {
          email: "new-reader@example.com",
          password: "password123",
          password_confirmation: "password123",
          legal_agreement: "1"
        }
      }
    end

    user = User.find_by!(email: "new-reader@example.com")
    assert_redirected_to library_url
    assert_not_nil user.terms_accepted_at
    assert_not_nil user.privacy_accepted_at
    assert_equal User::TERMS_VERSION, user.terms_version
    assert_equal User::PRIVACY_VERSION, user.privacy_version
  end

  test "signup is rejected without legal acceptance" do
    assert_no_difference("User.count") do
      post user_registration_url, params: {
        user: {
          email: "no-consent@example.com",
          password: "password123",
          password_confirmation: "password123"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select ".error-panel", /Legal agreement must be accepted/
  end
end
