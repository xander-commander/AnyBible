module Payments
  class StripeCheckout
    class ConfigurationError < StandardError; end

    def self.configured?
      ENV["STRIPE_SECRET_KEY"].present? && ENV["STRIPE_WEBHOOK_SECRET"].present?
    end

    def self.test_mode?
      ENV["STRIPE_SECRET_KEY"].to_s.start_with?("sk_test_")
    end

    def initialize(proof:, user:, success_url:, cancel_url:)
      @proof = proof
      @user = user
      @success_url = success_url
      @cancel_url = cancel_url
    end

    def create_or_resume(existing_session_id = nil)
      validate_configuration!
      Stripe.api_key = ENV.fetch("STRIPE_SECRET_KEY")
      if existing_session_id.present?
        existing_session = Stripe::Checkout::Session.retrieve(existing_session_id)
        return existing_session if existing_session.status == "open"
        raise ConfigurationError, "This payment is already processing." if existing_session.status == "complete"
      end

      Stripe::Checkout::Session.create(
        mode: "payment",
        customer_email: @user.email,
        success_url: @success_url,
        cancel_url: @cancel_url,
        client_reference_id: @proof.id.to_s,
        metadata: { print_proof_id: @proof.id.to_s },
        payment_intent_data: { metadata: { print_proof_id: @proof.id.to_s } },
        line_items: line_items
      )
    end

    private

    def validate_configuration!
      raise ConfigurationError, "Stripe test payments are not configured yet." unless self.class.configured?
      raise ConfigurationError, "Use a Stripe test secret key while Lulu is in sandbox mode." if Lulu::Client.environment == "sandbox" && !self.class.test_mode?
      raise ConfigurationError, "Calculate the current print price before checkout." unless @proof.retail_price_cents.to_i.positive? && @proof.marked_up_print_price_cents.to_i.positive? && @proof.currency.present?
    end

    def line_items
      items = [ {
        quantity: 1,
        price_data: {
          currency: @proof.currency.downcase,
          unit_amount: @proof.marked_up_print_price_cents,
          product_data: { name: "#{@proof.bible.title} · custom printed Bible" }
        }
      } ]
      if @proof.shipping_and_fees_cents.to_i.positive?
        items << {
          quantity: 1,
          price_data: {
            currency: @proof.currency.downcase,
            unit_amount: @proof.shipping_and_fees_cents,
            product_data: { name: "Shipping, fulfillment, and quoted taxes/fees" }
          }
        }
      end
      items
    end
  end
end
