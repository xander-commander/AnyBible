require "test_helper"

class Payments::PrintPriceTest < ActiveSupport::TestCase
  test "retail price marks up Lulu's complete quoted total in integer cents" do
    price = Payments::PrintPrice.new({ "total_cost_incl_tax" => "12.34", "currency" => "USD" }, markup_percent: 30)

    assert_equal 1234, price.lulu_cost_cents
    assert_equal 1605, price.retail_price_cents
    assert_equal "USD", price.currency
  end

  test "rejects unsupported currencies" do
    error = assert_raises(Payments::PrintPrice::ConfigurationError) do
      Payments::PrintPrice.new({ "total_cost_incl_tax" => "12.34", "currency" => "GBP" }, markup_percent: 30)
    end

    assert_match(/Only USD/, error.message)
  end
end
