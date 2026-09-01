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
  rescue JSON::ParserError, Stripe::SignatureVerificationError, InvalidEvent
    render plain: "Invalid Stripe webhook", status: :bad_request
  end

  private

  def fulfill_checkout(session)
    return unless session.payment_status == "paid"

    proof = PrintProof.find(session.metadata.print_proof_id)
    enqueue_fulfillment = false
    proof.with_lock do
      return if proof.ordered?
      raise InvalidEvent, "Checkout Session mismatch" unless ActiveSupport::SecurityUtils.secure_compare(proof.stripe_checkout_session_id.to_s, session.id.to_s)
      raise InvalidEvent, "Checkout amount mismatch" unless session.amount_total.to_i == proof.retail_price_cents && session.currency.to_s.upcase == proof.currency

      unless proof.paid?
        payment_intent_id = session.payment_intent.respond_to?(:id) ? session.payment_intent.id : session.payment_intent
        proof.update!(status: "paid", paid_at: Time.current, stripe_payment_intent_id: payment_intent_id)
      end
      enqueue_fulfillment = %w[paid fulfillment_failed].include?(proof.status)
    end
    FulfillPrintProofJob.perform_later(proof.id) if enqueue_fulfillment
  end
end
