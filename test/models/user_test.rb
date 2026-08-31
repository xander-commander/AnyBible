require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "display name prefers profile name and falls back to email" do
    user = users(:one)

    assert_equal "Maker", user.display_name

    user.full_name = "Alex Reader"
    assert_equal "Alex Reader", user.display_name
  end

  test "only the first user becomes an administrator" do
    User.destroy_all

    first_user = User.create!(
      email: "first@example.com",
      password: "password123",
      legal_agreement: "1"
    )
    later_user = User.create!(
      email: "later@example.com",
      password: "password123",
      legal_agreement: "1"
    )

    assert_predicate first_user, :admin?
    refute_predicate later_user, :admin?
  end
end
