module Payments
  class PrintPrice
    class ConfigurationError < StandardError; end

    DEFAULT_MARKUP_PERCENT = BigDecimal("250")
    FLAT_CONTIGUOUS_US_SHIPPING_CENTS = 600

    attr_reader :lulu_cost_cents, :lulu_print_cost_cents, :lulu_delivery_cost_cents, :shipping_and_fees_cents,
      :marked_up_print_price_cents, :retail_price_cents, :currency, :markup_percent

    def initialize(quote, markup_percent: self.class.markup_percent)
      @currency = quote.fetch("currency", "USD").to_s.upcase
      raise ConfigurationError, "Only USD Lulu quotes are currently supported." unless currency == "USD"

      @markup_percent = BigDecimal(markup_percent.to_s)
      raise ConfigurationError, "PRINT_MARKUP_PERCENT must be between 0 and 500." unless @markup_percent.between?(0, 500)

      total = BigDecimal(quote.fetch("total_cost_incl_tax").to_s)
      @lulu_cost_cents = (total * 100).round
      line_items = quote.fetch("line_item_costs")
      print_total = line_items.sum { |item| BigDecimal(item.fetch("total_cost_incl_tax").to_s) }
      @lulu_print_cost_cents = (print_total * 100).round
      @lulu_delivery_cost_cents = @lulu_cost_cents - @lulu_print_cost_cents
      @shipping_and_fees_cents = FLAT_CONTIGUOUS_US_SHIPPING_CENTS
      @marked_up_print_price_cents = (@lulu_print_cost_cents * (1 + (@markup_percent / 100))).ceil
      @retail_price_cents = @marked_up_print_price_cents + @shipping_and_fees_cents
      raise ConfigurationError, "Lulu returned an invalid order total." unless @lulu_cost_cents.positive?
      raise ConfigurationError, "Lulu returned an invalid cost breakdown." unless @lulu_print_cost_cents.positive? && @lulu_delivery_cost_cents >= 0
    rescue ArgumentError, KeyError
      raise ConfigurationError, "Lulu did not return a usable order total."
    end

    def self.markup_percent
      value = ENV.fetch("PRINT_MARKUP_PERCENT", DEFAULT_MARKUP_PERCENT.to_s("F"))
      BigDecimal(value)
    rescue ArgumentError
      raise ConfigurationError, "PRINT_MARKUP_PERCENT must be a number."
    end
  end
end
