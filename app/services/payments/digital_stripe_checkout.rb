module Payments
  class DigitalStripeCheckout
    class ConfigurationError < StandardError; end

    def self.configured?
      Payments::StripeCheckout.configured?
    end

    def self.test_mode?
      Payments::StripeCheckout.test_mode?
    end

    def initialize(purchase:, success_url:, cancel_url:)
      @purchase = purchase
      @success_url = success_url
      @cancel_url = cancel_url
    end

    def create_or_resume(existing_session_id = nil)
      validate_configuration!(allow_legacy_price: existing_session_id.present?)
      Stripe.api_key = ENV.fetch("STRIPE_SECRET_KEY")
      if existing_session_id.present?
        existing_session = Stripe::Checkout::Session.retrieve(existing_session_id)
        return existing_session if existing_session.status == "open"
        raise ConfigurationError, "This payment is already processing." if existing_session.status == "complete"
        @purchase.update!(price_cents: DigitalPurchase::PRICES.fetch(@purchase.file_type))
      end

      Stripe::Checkout::Session.create(
        mode: "payment",
        customer_email: @purchase.user.email,
        billing_address_collection: "required",
        shipping_address_collection: { allowed_countries: [ "US" ] },
        automatic_tax: { enabled: true },
        success_url: @success_url,
        cancel_url: @cancel_url,
        client_reference_id: @purchase.id.to_s,
        metadata: metadata,
        payment_intent_data: { metadata: metadata },
        line_items: line_items
      )
    end

    private

    def validate_configuration!(allow_legacy_price: false)
      raise ConfigurationError, "Stripe test payments are not configured yet." unless self.class.configured?
      raise ConfigurationError, "Use a Stripe test secret key while Lulu is in sandbox mode." if Lulu::Client.environment == "sandbox" && !self.class.test_mode?
      current_price = DigitalPurchase::PRICES[@purchase.file_type]
      valid_price = current_price == @purchase.price_cents || (allow_legacy_price && @purchase.price_cents.to_i.positive?)
      raise ConfigurationError, "Choose a supported digital format." unless valid_price
    end

    def metadata
      { digital_purchase_id: @purchase.id.to_s }
    end

    def line_items
      [ {
        quantity: 1,
        price_data: {
          currency: @purchase.currency.downcase,
          unit_amount: @purchase.price_cents,
          tax_behavior: "exclusive",
          product_data: {
            name: "#{@purchase.bible.title} · AnyBible #{@purchase.file_type.upcase}",
            tax_code: DigitalPurchase::TAX_CODE
          }
        }
      } ]
    end
  end
end
