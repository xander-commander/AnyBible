require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "terms are public" do
    get terms_url

    assert_response :success
    assert_select "h1", /Terms/
  end

  test "privacy policy is public" do
    get privacy_url

    assert_response :success
    assert_select "h1", /Privacy/
  end
end
