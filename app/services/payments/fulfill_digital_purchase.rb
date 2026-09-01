module Payments
  class FulfillDigitalPurchase
    class InvalidEvent < StandardError; end

    def self.call(session)
      return unless session.payment_status == "paid"

      purchase = DigitalPurchase.find(session.metadata["digital_purchase_id"])
      purchase.with_lock do
        return purchase if purchase.paid?

        verify_session!(purchase, session)
        payment_intent_id = session.payment_intent.respond_to?(:id) ? session.payment_intent.id : session.payment_intent
        purchase.update!(
          status: "paid",
          paid_at: Time.current,
          stripe_payment_intent_id: payment_intent_id,
          stripe_tax_cents: session.total_details.amount_tax.to_i,
          charged_total_cents: session.amount_total
        )
      end
      purchase
    end

    def self.verify_session!(purchase, session)
      unless ActiveSupport::SecurityUtils.secure_compare(purchase.stripe_checkout_session_id.to_s, session.id.to_s)
        raise InvalidEvent, "Checkout Session mismatch"
      end

      tax_cents = session.total_details.amount_tax.to_i
      expected_total = purchase.price_cents + tax_cents
      amounts_match = session.amount_subtotal.to_i == purchase.price_cents &&
        session.total_details.amount_shipping.to_i.zero? &&
        session.amount_total.to_i == expected_total &&
        session.currency.to_s.upcase == purchase.currency
      raise InvalidEvent, "Checkout amount mismatch" unless amounts_match
      raise InvalidEvent, "Stripe tax calculation incomplete" unless session.automatic_tax.status == "complete"

      shipping_details = session["shipping_details"] || session["collected_information"]&.shipping_details
      country = shipping_details&.address&.country.to_s.upcase
      raise InvalidEvent, "Digital purchases are temporarily available only in the United States" unless country == "US"
    end
    private_class_method :verify_session!
  end
end
