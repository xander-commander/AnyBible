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

      customer = create_customer
      Stripe::Checkout::Session.create(
        mode: "payment",
        customer: customer.id,
        automatic_tax: { enabled: true },
        success_url: @success_url,
        cancel_url: @cancel_url,
        client_reference_id: @proof.id.to_s,
        metadata: { print_proof_id: @proof.id.to_s },
        payment_intent_data: {
          metadata: { print_proof_id: @proof.id.to_s },
          shipping: stripe_shipping
        },
        line_items: line_items,
        shipping_options: shipping_options
      )
    end

    private

    def validate_configuration!
      raise ConfigurationError, "Stripe test payments are not configured yet." unless self.class.configured?
      raise ConfigurationError, "Use a Stripe test secret key while Lulu is in sandbox mode." if Lulu::Client.environment == "sandbox" && !self.class.test_mode?
      raise ConfigurationError, "Calculate the current print price before checkout." unless @proof.retail_price_cents.to_i.positive? && @proof.marked_up_print_price_cents.to_i.positive? && @proof.currency.present?
    end

    def line_items
      [ {
        quantity: 1,
        price_data: {
          currency: @proof.currency.downcase,
          unit_amount: @proof.marked_up_print_price_cents,
          tax_behavior: "exclusive",
          product_data: {
            name: "#{@proof.bible.title} · custom printed Bible",
            tax_code: "txcd_35010410"
          }
        }
      } ]
    end

    def shipping_options
      return [] unless @proof.shipping_and_fees_cents.to_i.positive?

      [ {
        shipping_rate_data: {
          type: "fixed_amount",
          display_name: "Lulu Mail shipping and fulfillment",
          fixed_amount: {
            amount: @proof.shipping_and_fees_cents,
            currency: @proof.currency.downcase
          },
          tax_behavior: "exclusive"
        }
      } ]
    end

    def create_customer
      customer = Stripe::Customer.create(
        email: @user.email,
        name: @proof.shipping_address.fetch("name"),
        address: stripe_address,
        shipping: stripe_shipping,
        metadata: { print_proof_id: @proof.id.to_s }
      )
      @proof.update!(stripe_customer_id: customer.id)
      customer
    end

    def stripe_shipping
      {
        name: @proof.shipping_address.fetch("name"),
        phone: @proof.shipping_address["phone_number"],
        address: stripe_address
      }
    end

    def stripe_address
      {
        line1: @proof.shipping_address.fetch("street1"),
        line2: @proof.shipping_address["street2"].presence,
        city: @proof.shipping_address.fetch("city"),
        state: @proof.shipping_address.fetch("state_code"),
        postal_code: @proof.shipping_address.fetch("postcode"),
        country: "US"
      }.compact
    end
  end
end
