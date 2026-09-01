require "test_helper"

class DigitalPurchaseTest < ActiveSupport::TestCase
  test "each user can purchase each Bible format only once" do
    DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "pdf",
      price_cents: 999, currency: "USD"
    )
    duplicate = DigitalPurchase.new(
      user: users(:two), bible: bibles(:public_bible), file_type: "pdf",
      price_cents: 999, currency: "USD"
    )

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:file_type], "has already been taken"
  end

  test "temporary prices are set in cents" do
    assert_equal 999, DigitalPurchase::PRICES.fetch("pdf")
    assert_equal 999, DigitalPurchase::PRICES.fetch("epub")
  end
end
