module Payments
  class PrintPrice
    class ConfigurationError < StandardError; end

    DEFAULT_MARKUP_PERCENT = BigDecimal("250")

    attr_reader :lulu_cost_cents, :retail_price_cents, :currency, :markup_percent

    def initialize(quote, markup_percent: self.class.markup_percent)
      @currency = quote.fetch("currency", "USD").to_s.upcase
      raise ConfigurationError, "Only USD Lulu quotes are currently supported." unless currency == "USD"

      @markup_percent = BigDecimal(markup_percent.to_s)
      raise ConfigurationError, "PRINT_MARKUP_PERCENT must be between 0 and 500." unless @markup_percent.between?(0, 500)

      total = BigDecimal(quote.fetch("total_cost_incl_tax").to_s)
      @lulu_cost_cents = (total * 100).round
      @retail_price_cents = (@lulu_cost_cents * (1 + (@markup_percent / 100))).ceil
      raise ConfigurationError, "Lulu returned an invalid order total." unless @lulu_cost_cents.positive?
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
