require "test_helper"

class Admin::LibraryTextsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "anonymous visitor is sent to login" do
    get admin_root_url

    assert_redirected_to new_user_session_url
  end

  test "ordinary user cannot access admin library" do
    sign_in users(:one)

    get admin_root_url
    assert_response :not_found
  end

  test "administrator can view library shelves" do
    sign_in users(:admin)

    get admin_root_url
    assert_response :success
    assert_select ".admin-shelf", LibraryText::COLLECTIONS.size
  end

  test "administrator can save an individual text" do
    sign_in users(:admin)

    assert_difference("LibraryText.count") do
      post admin_library_texts_url, params: {
        library_text: {
          title: "Didache",
          version: "Public domain source",
          collection: "early_church",
          status: "in_progress",
          notes: "Formatting underway.",
          formatted_text: "The teaching of the Lord.",
          position: 1
        }
      }
    end

    text = LibraryText.order(:created_at).last
    assert_redirected_to admin_library_text_url(text)
    assert_equal users(:admin), text.uploaded_by
  end
end
