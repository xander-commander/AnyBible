require "test_helper"

class Payments::DigitalStripeCheckoutTest < ActiveSupport::TestCase
  test "digital checkout uses the server price, downloaded-book tax code, and US address collection" do
    purchase = DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "pdf",
      price_cents: 999, currency: "USD"
    )
    checkout = Payments::DigitalStripeCheckout.new(
      purchase: purchase,
      success_url: "https://example.com/success",
      cancel_url: "https://example.com/cancel"
    )

    captured = nil
    session = Struct.new(:id, :url).new("cs_test_pdf", "https://checkout.stripe.test/pdf")
    original_create = Stripe::Checkout::Session.method(:create)
    Stripe::Checkout::Session.define_singleton_method(:create) do |attributes|
      captured = attributes
      session
    end
    old_secret = ENV["STRIPE_SECRET_KEY"]
    old_webhook = ENV["STRIPE_WEBHOOK_SECRET"]
    ENV["STRIPE_SECRET_KEY"] = "sk_test_anybible"
    ENV["STRIPE_WEBHOOK_SECRET"] = "whsec_anybible"

    assert_equal session, checkout.create_or_resume
    item = captured.fetch(:line_items).sole

    assert_equal 999, item.dig(:price_data, :unit_amount)
    assert_equal "usd", item.dig(:price_data, :currency)
    assert_equal "exclusive", item.dig(:price_data, :tax_behavior)
    assert_equal DigitalPurchase::TAX_CODE, item.dig(:price_data, :product_data, :tax_code)
    assert_equal "txcd_10302000", DigitalPurchase::TAX_CODE
    assert_equal({ allowed_countries: [ "US" ] }, captured.fetch(:shipping_address_collection))
    assert_equal true, captured.dig(:automatic_tax, :enabled)
    assert_equal({ digital_purchase_id: purchase.id.to_s }, captured.fetch(:metadata))
  ensure
    Stripe::Checkout::Session.define_singleton_method(:create, original_create) if original_create
    ENV["STRIPE_SECRET_KEY"] = old_secret
    ENV["STRIPE_WEBHOOK_SECRET"] = old_webhook
  end
end
