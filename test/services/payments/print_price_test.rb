require "test_helper"

class Payments::PrintPriceTest < ActiveSupport::TestCase
  test "retail price marks up printing and adds flat lower-48 shipping in integer cents" do
    price = Payments::PrintPrice.new(quote(total: "12.34", print: "8.00"), markup_percent: 30)

    assert_equal 1234, price.lulu_cost_cents
    assert_equal 800, price.lulu_print_cost_cents
    assert_equal 434, price.lulu_delivery_cost_cents
    assert_equal 600, price.shipping_and_fees_cents
    assert_equal 1040, price.marked_up_print_price_cents
    assert_equal 1640, price.retail_price_cents
    assert_equal "USD", price.currency
  end

  test "the configured default is a 250 percent markup" do
    price = Payments::PrintPrice.new(quote(total: "10.00", print: "8.00"))

    assert_equal 1000, price.lulu_cost_cents
    assert_equal 2800, price.marked_up_print_price_cents
    assert_equal 200, price.lulu_delivery_cost_cents
    assert_equal 600, price.shipping_and_fees_cents
    assert_equal 3400, price.retail_price_cents
    assert_equal BigDecimal("250"), price.markup_percent
  end

  test "rejects unsupported currencies" do
    error = assert_raises(Payments::PrintPrice::ConfigurationError) do
      Payments::PrintPrice.new(quote(total: "12.34", print: "8.00", currency: "GBP"), markup_percent: 30)
    end

    assert_match(/Only USD/, error.message)
  end

  private

  def quote(total:, print:, currency: "USD")
    {
      "total_cost_incl_tax" => total,
      "currency" => currency,
      "line_item_costs" => [ { "total_cost_incl_tax" => print } ],
      "shipping_cost" => { "total_cost_incl_tax" => (BigDecimal(total) - BigDecimal(print)).to_s("F") }
    }
  end
end
