require "test_helper"

class DigitalPurchasesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "checkout requires an account" do
    post bible_digital_purchases_url(bibles(:public_bible)), params: { digital_purchase: { file_type: "pdf" } }

    assert_redirected_to new_user_session_url
  end

  test "checkout stores the server price and redirects to Stripe" do
    sign_in users(:two)
    session = Struct.new(:id, :url).new("cs_test_digital", "https://checkout.stripe.test/session")
    checkout = Object.new
    checkout.define_singleton_method(:create_or_resume) { |existing_id| raise "unexpected existing session" if existing_id; session }
    original_new = Payments::DigitalStripeCheckout.method(:new)
    Payments::DigitalStripeCheckout.define_singleton_method(:new) { |**| checkout }

    post bible_digital_purchases_url(bibles(:public_bible)), params: {
      digital_purchase: { file_type: "pdf", price_cents: 1 }
    }

    assert_response :see_other
    assert_redirected_to session.url
    purchase = users(:two).digital_purchases.find_by!(bible: bibles(:public_bible), file_type: "pdf")
    assert_equal 999, purchase.price_cents
    assert_equal "cs_test_digital", purchase.stripe_checkout_session_id
  ensure
    Payments::DigitalStripeCheckout.define_singleton_method(:new, original_new) if original_new
  end

  test "an existing entitlement skips checkout" do
    sign_in users(:two)
    DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "epub",
      price_cents: 799, currency: "USD", status: "paid", paid_at: Time.current
    )

    post bible_digital_purchases_url(bibles(:public_bible)), params: { digital_purchase: { file_type: "epub" } }

    assert_redirected_to bible_url(bibles(:public_bible), anchor: "export")
    assert_equal "Your EPUB is already purchased. Download it below.", flash[:notice]
  end

  test "another user's private Bible cannot be purchased" do
    sign_in users(:two)

    post bible_digital_purchases_url(bibles(:private_bible)), params: { digital_purchase: { file_type: "pdf" } }

    assert_response :not_found
  end

  test "the Stripe return confirms payment and unlocks the download" do
    sign_in users(:two)
    purchase = DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "pdf", price_cents: 999,
      currency: "USD", stripe_checkout_session_id: "cs_test_return"
    )
    session = Stripe::Checkout::Session.construct_from(
      id: purchase.stripe_checkout_session_id,
      payment_status: "paid",
      amount_subtotal: 999,
      amount_total: 1078,
      currency: "usd",
      payment_intent: "pi_test_return",
      automatic_tax: { status: "complete" },
      total_details: { amount_shipping: 0, amount_tax: 79 },
      shipping_details: { address: { country: "US" } },
      metadata: { digital_purchase_id: purchase.id.to_s }
    )
    original_retrieve = Stripe::Checkout::Session.method(:retrieve)
    Stripe::Checkout::Session.define_singleton_method(:retrieve) { |session_id| raise "wrong session" unless session_id == session.id; session }
    old_secret = ENV["STRIPE_SECRET_KEY"]
    ENV["STRIPE_SECRET_KEY"] = "sk_test_anybible"

    get success_digital_purchase_url(purchase), params: { session_id: session.id }

    assert_redirected_to bible_url(bibles(:public_bible), download: "pdf", anchor: "export")
    assert purchase.reload.paid?
    assert_equal "pi_test_return", purchase.stripe_payment_intent_id
  ensure
    Stripe::Checkout::Session.define_singleton_method(:retrieve, original_retrieve) if original_retrieve
    ENV["STRIPE_SECRET_KEY"] = old_secret
  end
end
