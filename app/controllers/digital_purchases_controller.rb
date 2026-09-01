class DigitalPurchasesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_bible, only: :create
  before_action :ensure_visible!, only: :create
  before_action :set_purchase, only: :success

  def create
    file_type = params.require(:digital_purchase).require(:file_type).to_s
    price_cents = DigitalPurchase::PRICES.fetch(file_type)
    purchase = current_user.digital_purchases.find_or_initialize_by(bible: @bible, file_type: file_type)

    if purchase.paid?
      redirect_to bible_path(@bible, anchor: "export"), notice: "Your #{file_type.upcase} is already purchased. Download it below."
      return
    end

    purchase.assign_attributes(currency: "USD", status: "pending")
    purchase.price_cents = price_cents if purchase.new_record? || purchase.stripe_checkout_session_id.blank?
    purchase.save!
    purchase.with_lock do
      session = Payments::DigitalStripeCheckout.new(
        purchase: purchase,
        success_url: "#{success_digital_purchase_url(purchase)}?session_id={CHECKOUT_SESSION_ID}",
        cancel_url: bible_url(@bible, checkout: "cancelled", anchor: "export")
      ).create_or_resume(purchase.stripe_checkout_session_id)
      purchase.update!(stripe_checkout_session_id: session.id)
      redirect_to session.url, allow_other_host: true, status: :see_other
    end
  rescue KeyError, ActionController::ParameterMissing
    redirect_to bible_path(@bible, anchor: "export"), alert: "Choose PDF or EPUB."
  rescue Payments::DigitalStripeCheckout::ConfigurationError, Stripe::StripeError => error
    redirect_to bible_path(@bible, anchor: "export"), alert: error.message
  end

  def success
    session_id = params.require(:session_id)
    unless ActiveSupport::SecurityUtils.secure_compare(@purchase.stripe_checkout_session_id.to_s, session_id.to_s)
      raise ActiveRecord::RecordNotFound
    end

    Stripe.api_key = ENV.fetch("STRIPE_SECRET_KEY")
    session = Stripe::Checkout::Session.retrieve(session_id)
    Payments::FulfillDigitalPurchase.call(session)
    unless @purchase.reload.paid?
      redirect_to bible_path(@purchase.bible, anchor: "export"), alert: "Stripe is still confirming your payment. Refresh this page in a moment."
      return
    end

    redirect_to bible_path(@purchase.bible, download: @purchase.file_type, anchor: "export"), notice: "Payment confirmed. Your #{@purchase.file_type.upcase} is ready to download."
  rescue KeyError, Stripe::StripeError, Payments::FulfillDigitalPurchase::InvalidEvent => error
    redirect_to bible_path(@purchase.bible, anchor: "export"), alert: error.message
  end

  private

  def set_bible
    @bible = Bible.find_by!(slug: params[:bible_slug])
  end

  def ensure_visible!
    return if @bible.public? || @bible.user == current_user

    raise ActiveRecord::RecordNotFound
  end

  def set_purchase
    @purchase = current_user.digital_purchases.find(params[:id])
  end
end
