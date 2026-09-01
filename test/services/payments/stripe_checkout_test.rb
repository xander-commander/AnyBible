require "test_helper"

class Payments::StripeCheckoutTest < ActiveSupport::TestCase
  test "Stripe taxes the Bible and represents flat lower-48 delivery as shipping" do
    proof = PrintProof.new(
      bible: bibles(:public_bible),
      page_count: 128,
      binding_type: "paperback",
      cover_color: "navy",
      currency: "USD",
      marked_up_print_price_cents: 2800,
      shipping_and_fees_cents: 600,
      retail_price_cents: 3400,
      shipping_address: {
        "name" => "Alex Reader", "street1" => "123 Main Street", "city" => "Los Angeles",
        "state_code" => "CA", "postcode" => "90001", "country_code" => "US",
        "phone_number" => "310-555-0100"
      }
    )
    checkout = Payments::StripeCheckout.new(
      proof:,
      user: users(:one),
      success_url: "https://example.com/success",
      cancel_url: "https://example.com/cancel"
    )

    items = checkout.send(:line_items)

    shipping_options = checkout.send(:shipping_options)

    assert_equal [ 2800 ], items.map { |item| item.dig(:price_data, :unit_amount) }
    assert_equal "txcd_35010410", items.first.dig(:price_data, :product_data, :tax_code)
    assert_equal "exclusive", items.first.dig(:price_data, :tax_behavior)
    assert_equal 600, shipping_options.first.dig(:shipping_rate_data, :fixed_amount, :amount)
    assert_equal "Shipping and handling · 50 states", shipping_options.first.dig(:shipping_rate_data, :display_name)
    assert_equal "exclusive", shipping_options.first.dig(:shipping_rate_data, :tax_behavior)
  end
end
