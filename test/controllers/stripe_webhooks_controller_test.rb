require "test_helper"

class StripeWebhooksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "a paid matching Checkout Session records payment and enqueues Lulu fulfillment once" do
    proof = create_checkout_proof
    session = {
      id: proof.stripe_checkout_session_id,
      object: "checkout.session",
      payment_status: "paid",
      amount_subtotal: proof.marked_up_print_price_cents,
      amount_total: proof.retail_price_cents + 123,
      currency: "usd",
      payment_intent: "pi_test_123",
      automatic_tax: { status: "complete" },
      total_details: { amount_shipping: proof.shipping_and_fees_cents, amount_tax: 123 },
      metadata: { print_proof_id: proof.id.to_s }
    }

    with_signed_event(session) do |payload, signature|
      assert_enqueued_with(job: FulfillPrintProofJob, args: [ proof.id ]) do
        post stripe_webhook_url, params: payload, headers: { "Stripe-Signature" => signature, "Content-Type" => "application/json" }
      end
    end

    assert_response :success
    assert proof.reload.paid?
    assert_equal "paid", proof.status
    assert_equal "pi_test_123", proof.stripe_payment_intent_id
    assert_equal 123, proof.stripe_tax_cents
    assert_equal proof.retail_price_cents + 123, proof.charged_total_cents
  end

  test "a mismatched checkout amount is rejected and not fulfilled" do
    proof = create_checkout_proof
    session = {
      id: proof.stripe_checkout_session_id,
      object: "checkout.session",
      payment_status: "paid",
      amount_subtotal: 1,
      amount_total: 1,
      currency: "usd",
      payment_intent: "pi_test_bad",
      automatic_tax: { status: "complete" },
      total_details: { amount_shipping: proof.shipping_and_fees_cents, amount_tax: 0 },
      metadata: { print_proof_id: proof.id.to_s }
    }

    with_signed_event(session) do |payload, signature|
      assert_no_enqueued_jobs do
        post stripe_webhook_url, params: payload, headers: { "Stripe-Signature" => signature, "Content-Type" => "application/json" }
      end
    end

    assert_response :bad_request
    assert_not proof.reload.paid?
  end

  test "a paid digital Checkout Session unlocks the purchased format without a Lulu job" do
    purchase = DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "epub",
      price_cents: 799, currency: "USD", stripe_checkout_session_id: "cs_test_digital"
    )
    session = {
      id: purchase.stripe_checkout_session_id,
      object: "checkout.session",
      payment_status: "paid",
      amount_subtotal: 799,
      amount_total: 861,
      currency: "usd",
      payment_intent: "pi_test_digital",
      automatic_tax: { status: "complete" },
      total_details: { amount_shipping: 0, amount_tax: 62 },
      shipping_details: { address: { country: "US" } },
      metadata: { digital_purchase_id: purchase.id.to_s }
    }

    with_signed_event(session) do |payload, signature|
      assert_no_enqueued_jobs do
        post stripe_webhook_url, params: payload, headers: { "Stripe-Signature" => signature, "Content-Type" => "application/json" }
      end
    end

    assert_response :success
    assert purchase.reload.paid?
    assert_equal "pi_test_digital", purchase.stripe_payment_intent_id
    assert_equal 62, purchase.stripe_tax_cents
    assert_equal 861, purchase.charged_total_cents
  end

  private

  def with_signed_event(session)
    secret = "whsec_test_anybible"
    timestamp = Time.now
    payload = { id: "evt_test_123", object: "event", type: "checkout.session.completed", data: { object: session } }.to_json
    digest = Stripe::Webhook::Signature.compute_signature(timestamp, payload, secret)
    signature = Stripe::Webhook::Signature.generate_header(timestamp, digest)
    previous = ENV["STRIPE_WEBHOOK_SECRET"]
    ENV["STRIPE_WEBHOOK_SECRET"] = secret
    yield payload, signature
  ensure
    ENV["STRIPE_WEBHOOK_SECRET"] = previous
  end

  def create_checkout_proof
    proof = bibles(:public_bible).create_print_proof!(
      page_count: 128,
      binding_type: "paperback",
      cover_color: "navy",
      approved_at: Time.current,
      status: "payment_pending",
      shipping_address: { "country_code" => "US" },
      quoted_cost: { "total_cost_incl_tax" => "12.34" },
      lulu_cost_cents: 1234,
      lulu_print_cost_cents: 800,
      marked_up_print_price_cents: 1400,
      shipping_and_fees_cents: 205,
      retail_price_cents: 1605,
      currency: "USD",
      markup_percent: 30,
      stripe_checkout_session_id: "cs_test_123"
    )
    proof.interior.attach(io: StringIO.new("%PDF-1.4 interior"), filename: "interior.pdf", content_type: "application/pdf")
    proof.cover.attach(io: StringIO.new("%PDF-1.4 cover"), filename: "cover.pdf", content_type: "application/pdf")
    proof
  end
end
