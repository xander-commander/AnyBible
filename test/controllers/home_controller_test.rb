require "test_helper"

class HomeControllerTest < ActionDispatch::IntegrationTest
  test "logo links visitors to the landing page" do
    get root_url

    assert_response :success
    assert_select "a.wordmark[href='#{root_path}'][aria-label='AnyBible home']", count: 1
  end

  test "future library collections are expanded" do
    get root_url

    assert_response :success
    assert_select ".future-catalog details[open]", count: 3
    assert_select ".future-catalog details[open] li", count: 62
  end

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
