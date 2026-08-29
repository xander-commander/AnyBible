require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  test "signup requires and records legal acceptance then opens dashboard" do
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
    assert_redirected_to bibles_url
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
