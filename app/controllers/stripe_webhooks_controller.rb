class StripeWebhooksController < ActionController::Base
  class InvalidEvent < StandardError; end

  skip_forgery_protection

  def create
    event = Stripe::Webhook.construct_event(
      request.raw_post,
      request.headers["Stripe-Signature"],
      ENV.fetch("STRIPE_WEBHOOK_SECRET")
    )

    fulfill_checkout(event.data.object) if event.type == "checkout.session.completed"
    head :ok
  rescue KeyError
    render plain: "Stripe webhook is not configured", status: :service_unavailable
  rescue JSON::ParserError, Stripe::SignatureVerificationError, InvalidEvent, Payments::FulfillDigitalPurchase::InvalidEvent
    render plain: "Invalid Stripe webhook", status: :bad_request
  end

  private

  def fulfill_checkout(session)
    return unless session.payment_status == "paid"

    if session.metadata["digital_purchase_id"].present?
      Payments::FulfillDigitalPurchase.call(session)
    elsif session.metadata["print_proof_id"].present?
      fulfill_print_checkout(session)
    end
  end

  def fulfill_print_checkout(session)
    proof = PrintProof.find(session.metadata["print_proof_id"])
    enqueue_fulfillment = false
    proof.with_lock do
      return if proof.ordered?
      raise InvalidEvent, "Checkout Session mismatch" unless ActiveSupport::SecurityUtils.secure_compare(proof.stripe_checkout_session_id.to_s, session.id.to_s)
      tax_cents = session.total_details.amount_tax.to_i
      shipping_cents = session.total_details.amount_shipping.to_i
      expected_total = proof.marked_up_print_price_cents + shipping_cents + tax_cents
      amounts_match = session.amount_subtotal.to_i == proof.marked_up_print_price_cents &&
        shipping_cents == proof.shipping_and_fees_cents &&
        session.amount_total.to_i == expected_total &&
        session.currency.to_s.upcase == proof.currency
      raise InvalidEvent, "Checkout amount mismatch" unless amounts_match
      raise InvalidEvent, "Stripe tax calculation incomplete" unless session.automatic_tax.status == "complete"

      unless proof.paid?
        payment_intent_id = session.payment_intent.respond_to?(:id) ? session.payment_intent.id : session.payment_intent
        proof.update!(
          status: "paid",
          paid_at: Time.current,
          stripe_payment_intent_id: payment_intent_id,
          stripe_tax_cents: tax_cents,
          charged_total_cents: session.amount_total
        )
      end
      enqueue_fulfillment = %w[paid fulfillment_failed].include?(proof.status)
    end
    FulfillPrintProofJob.perform_later(proof.id) if enqueue_fulfillment
  end
end
