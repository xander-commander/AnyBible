require "test_helper"

class FeedbacksControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "anonymous visitor is sent to login" do
    get new_request_url
    assert_redirected_to new_user_session_url
  end

  test "signed in user can choose a contact request type" do
    sign_in users(:one)
    get new_request_url

    assert_response :success
    assert_select "[data-testid='request-category-picker'] a", 3
    assert_select "a", { text: "Request support", count: 1 } do |links|
      assert_equal new_request_path(category: :support), links.first["href"]
    end
  end

  test "signed in user can submit feedback" do
    sign_in users(:one)

    assert_difference("users(:one).feedbacks.count") do
      post requests_url, params: { feedback: { category: "feedback", message: "The book picker is clear." } }
    end

    assert_redirected_to requests_url
    assert_equal "The book picker is clear.", users(:one).feedbacks.order(:created_at).last.message
  end

  test "invalid feedback is shown on the form" do
    sign_in users(:one)
    post requests_url, params: { feedback: { category: "support", message: "" } }

    assert_response :unprocessable_entity
    assert_select ".error-panel", /Message can't be blank/
  end

  test "request history only shows the current users requests" do
    users(:one).feedbacks.create!(category: :support, message: "Please help me export.", admin_response: "We can help.")
    users(:two).feedbacks.create!(category: :suggestion, message: "Someone else's idea.")
    sign_in users(:one)
    get requests_url

    assert_response :success
    assert_select "[data-testid='user-feedback']", 1
    assert_select ".request-response", /We can help/
    assert_select "body", { text: /Someone else's idea/, count: 0 }
  end

  test "signed in navigation includes contact and dark mode controls" do
    sign_in users(:one)
    get library_url

    assert_response :success
    assert_select "details.contact-menu summary", "Contact"
    assert_select "a[href='#{requests_path}']", "My requests"
    assert_select "nav[aria-label='Main navigation'] a[href='#{admin_lulu_path}']", count: 0
    assert_select "body[data-controller~='theme'][data-authenticated='true'][data-theme-storage-key='anybible-theme']"
    assert_select "button.theme-toggle[data-action='theme#toggle'][aria-label='Switch to dark mode']"
  end
end
