require "test_helper"

class Payments::StripeCheckoutTest < ActiveSupport::TestCase
  test "Stripe receives the marked-up Bible and pass-through delivery as separate line items" do
    proof = PrintProof.new(
      bible: bibles(:public_bible),
      page_count: 128,
      binding_type: "paperback",
      cover_color: "navy",
      currency: "USD",
      marked_up_print_price_cents: 2800,
      shipping_and_fees_cents: 800,
      retail_price_cents: 3600
    )
    checkout = Payments::StripeCheckout.new(
      proof:,
      user: users(:one),
      success_url: "https://example.com/success",
      cancel_url: "https://example.com/cancel"
    )

    items = checkout.send(:line_items)

    assert_equal [ 2800, 800 ], items.map { |item| item.dig(:price_data, :unit_amount) }
    assert_equal 3600, items.sum { |item| item.dig(:price_data, :unit_amount) }
    assert_equal "Shipping, fulfillment, and quoted taxes/fees", items.last.dig(:price_data, :product_data, :name)
  end
end
