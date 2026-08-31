require "test_helper"

class Admin::FeedbacksControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @feedback = users(:one).feedbacks.create!(category: :support, message: "My export needs help.")
  end

  test "ordinary user cannot manage contact requests" do
    sign_in users(:one)
    get admin_requests_url
    assert_response :not_found
  end

  test "administrator can view contact requests" do
    sign_in users(:admin)
    get admin_requests_url

    assert_response :success
    assert_select ".admin-request-list article", 1
    assert_select "p", /My export needs help/
  end

  test "administrator can respond to and resolve a request" do
    sign_in users(:admin)

    patch admin_request_url(@feedback), params: {
      feedback: { status: "resolved", admin_response: "The corrected export is ready." }
    }

    assert_redirected_to admin_requests_url
    assert_predicate @feedback.reload, :resolved?
    assert_equal "The corrected export is ready.", @feedback.admin_response
  end

  test "administrator can delete a request" do
    sign_in users(:admin)

    assert_difference("Feedback.count", -1) do
      delete admin_request_url(@feedback)
    end

    assert_redirected_to admin_requests_url
  end
end
