require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "display name prefers profile name and falls back to email" do
    user = users(:one)

    assert_equal "Maker", user.display_name

    user.full_name = "Alex Reader"
    assert_equal "Alex Reader", user.display_name
  end
end
