class PrintProofsController < ApplicationController
  CONTIGUOUS_US_STATE_CODES = %w[
    AL AR AZ CA CO CT DC DE FL GA IA ID IL IN KS KY LA MA MD ME MI MN MO MS MT
    NC ND NE NH NJ NM NV NY OH OK OR PA RI SC SD TN TX UT VA VT WA WI WV WY
  ].freeze

  before_action :authenticate_user!
  before_action :set_bible
  before_action :ensure_owner!
  before_action :set_proof, except: %i[create cover_dimensions]

  def cover_dimensions
    page_count = Integer(params[:page_count])
    binding_type = params[:binding_type].to_s
    cover_color = params[:cover_color].to_s
    paper_type = params[:paper_type].presence || PrintProof::DEFAULT_PAPER_TYPE
    cover_finish = params[:cover_finish].presence || PrintProof::DEFAULT_COVER_FINISH
    package_id = PrintProof.package_id_for(binding_type, cover_color, paper_type, cover_finish)
    minimum_pages = PrintProof.minimum_pages_for(binding_type)
    unless page_count.between?(minimum_pages, 800)
      label = PrintProof::BINDINGS.fetch(binding_type).fetch(:label)
      render json: { error: "This edition is #{page_count} pages; #{label} accepts #{minimum_pages}–800 pages." }, status: :unprocessable_entity
      return
    end

    dimensions = if Lulu::Client.configured?
      Lulu::Client.new.cover_dimensions(pod_package_id: package_id, page_count:, unit: "pt")
    elsif Rails.env.development?
      local_cover_dimensions(page_count, binding_type)
    else
      raise Lulu::Client::Error, "Lulu API credentials are not configured."
    end
    render json: dimensions.slice("width", "height", "unit").merge(
      "pod_package_id" => package_id,
      "paper_type" => paper_type,
      "cover_finish" => cover_finish,
      "minimum_pages" => minimum_pages,
      "maximum_pages" => 800
    )
  rescue ArgumentError, KeyError
    render json: { error: "Choose a supported binding, paper, and cover color." }, status: :unprocessable_entity
  rescue Lulu::Client::Error => error
    render json: { error: error.message }, status: :bad_gateway
  end

  def create
    @proof = @bible.print_proof || @bible.build_print_proof
    raise Lulu::Client::Error, "A print proof with an active or paid checkout cannot be regenerated." if @proof.stripe_checkout_session_id.present? || @proof.paid?
    @proof.assign_attributes(proof_params.merge(status: "draft", approved_at: nil, shipping_address: {}, quoted_cost: {}, lulu_print_job_id: nil, **cleared_payment_attributes))
    PrintProof.transaction do
      # Persist the selected product first. Active Storage immediately saves
      # persisted records when attaching, so doing this in order prevents an
      # attachment callback from keeping the previous binding and color.
      @proof.save!
      @proof.interior.attach(params.require(:interior))
      @proof.cover.attach(params.require(:cover))
      @proof.save!
    end
    render json: { redirect_url: bible_path(@bible, anchor: "print-proof") }, status: :created
  rescue ActiveRecord::RecordInvalid => error
    render json: { error: error.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  rescue Lulu::Client::Error => error
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def approve
    if @proof.stripe_checkout_session_id.present? || @proof.paid?
      redirect_to bible_path(@bible, anchor: "print-proof"), alert: "A print proof with an active or paid checkout cannot be changed."
      return
    end

    unless @proof.interior.attached? && @proof.cover.attached?
      redirect_to bible_path(@bible, anchor: "print-proof"), alert: "Generate both print files before approving the proof."
      return
    end

    @proof.update!(approved_at: Time.current, status: "approved", quoted_cost: {}, **cleared_payment_attributes)
    redirect_to bible_path(@bible, anchor: "print-proof"), notice: "Cover and interior approved. Enter the shipping address to calculate the print price."
  end

  def quote
    require_approved_proof!
    raise Lulu::Client::Error, "A print order with an active or paid checkout cannot be repriced." if @proof.stripe_checkout_session_id.present? || @proof.paid?
    address = normalized_shipping_address
    enforce_shipping_region!(address)
    quote = Lulu::ProofOrder.new(proof: @proof, shipping_address: address, contact_email: current_user.email).quote
    price = Payments::PrintPrice.new(quote)
    @proof.update!(
      shipping_address: address,
      quoted_cost: quote,
      status: "quoted",
      lulu_cost_cents: price.lulu_cost_cents,
      lulu_print_cost_cents: price.lulu_print_cost_cents,
      shipping_and_fees_cents: price.shipping_and_fees_cents,
      marked_up_print_price_cents: price.marked_up_print_price_cents,
      retail_price_cents: price.retail_price_cents,
      currency: price.currency,
      markup_percent: price.markup_percent,
      stripe_checkout_session_id: nil,
      stripe_payment_intent_id: nil,
      stripe_customer_id: nil,
      stripe_tax_cents: nil,
      charged_total_cents: nil,
      paid_at: nil,
      fulfillment_error: nil
    )
    redirect_to bible_path(@bible, anchor: "print-proof"), notice: "Your exact AnyBible print price is ready. Review it before test checkout."
  rescue Lulu::Client::Error, Payments::PrintPrice::ConfigurationError, ActionController::ParameterMissing => error
    redirect_to bible_path(@bible, anchor: "print-proof"), alert: error.message
  end

  def checkout
    @proof.with_lock do
      raise Payments::StripeCheckout::ConfigurationError, "Calculate a fresh print price before checkout." unless @proof.quoted?
      raise Payments::StripeCheckout::ConfigurationError, "The print price is more than 30 minutes old. Refresh it before checkout." if @proof.updated_at < 30.minutes.ago
      enforce_shipping_region!(@proof.shipping_address)
      session = Payments::StripeCheckout.new(
        proof: @proof,
        user: current_user,
        success_url: bible_url(@bible, checkout: "success", anchor: "print-proof"),
        cancel_url: bible_url(@bible, checkout: "cancelled", anchor: "print-proof")
      ).create_or_resume(@proof.stripe_checkout_session_id)
      @proof.update!(status: "payment_pending", stripe_checkout_session_id: session.id)
      redirect_to session.url, allow_other_host: true, status: :see_other
    end
  rescue Lulu::Client::Error, Payments::StripeCheckout::ConfigurationError, Stripe::StripeError => error
    redirect_to bible_path(@bible, anchor: "print-proof"), alert: error.message
  end

  private

  def set_bible
    @bible = Bible.find_by!(slug: params[:bible_slug])
  end

  def ensure_owner!
    raise ActiveRecord::RecordNotFound unless @bible.user == current_user
  end

  def set_proof
    @proof = @bible.print_proof || raise(ActiveRecord::RecordNotFound)
  end

  def proof_params
    params.permit(:page_count, :binding_type, :cover_color, :paper_type, :cover_finish, :interior, :cover, :bible_slug).slice(:page_count, :binding_type, :cover_color, :paper_type, :cover_finish)
  end

  def require_approved_proof!
    raise Lulu::Client::Error, "Approve the cover and interior before requesting a price." unless @proof.approved?
  end

  def normalized_shipping_address
    permitted = params.require(:shipping_address).permit(:name, :street1, :street2, :city, :state_code, :postcode, :country_code, :phone_number, :email)
    address = permitted.to_h.transform_values { |value| value.to_s.strip }
    address["country_code"] = address.fetch("country_code").upcase
    address["state_code"] = address.fetch("state_code", "").upcase
    required = %w[name street1 city postcode country_code phone_number]
    missing = required.select { |key| address[key].blank? }
    raise Lulu::Client::Error, "Complete the shipping address: #{missing.join(", ")}." if missing.any?
    address
  end

  def enforce_shipping_region!(address)
    raise Lulu::Client::Error, "Print orders are temporarily available only in the contiguous United States." unless address["country_code"].to_s.upcase == "US"
    raise Lulu::Client::Error, "Enter a valid two-letter state code for the contiguous United States." unless CONTIGUOUS_US_STATE_CODES.include?(address["state_code"].to_s.upcase)
  end

  def cleared_payment_attributes
    {
      lulu_cost_cents: nil,
      lulu_print_cost_cents: nil,
      shipping_and_fees_cents: nil,
      marked_up_print_price_cents: nil,
      retail_price_cents: nil,
      currency: nil,
      markup_percent: nil,
      stripe_checkout_session_id: nil,
      stripe_payment_intent_id: nil,
      stripe_customer_id: nil,
      stripe_tax_cents: nil,
      charged_total_cents: nil,
      paid_at: nil,
      fulfillment_error: nil
    }
  end

  # Lulu supplies the production dimensions. This approximation exists only so
  # local development can render a visual proof without storing API credentials.
  def local_cover_dimensions(page_count, binding_type)
    if binding_type == "paperback"
      spine_width = ((page_count / 444.0) + 0.06) * 72
      { "width" => (432 * 2 + 18 + spine_width).round(3), "height" => 666.0, "unit" => "pt" }
    elsif binding_type == "casewrap"
      spine_width = hardcover_spine_width(page_count) * 72
      { "width" => (2 * 45 + 2 * 450 + spine_width).round(3), "height" => 774.0, "unit" => "pt" }
    else
      spine_width = hardcover_spine_width(page_count) * 72
      { "width" => (2 * 18 + 2 * 243 + 2 * 450 + spine_width).round(3), "height" => 702.0, "unit" => "pt" }
    end
  end

  def hardcover_spine_width(page_count)
    thresholds = {
      84 => 0.25, 140 => 0.5, 168 => 0.625, 194 => 0.6875, 222 => 0.75,
      250 => 0.8125, 278 => 0.875, 306 => 0.9375, 334 => 1.0, 360 => 1.0625,
      388 => 1.125, 416 => 1.1875, 444 => 1.25, 472 => 1.3125, 500 => 1.375,
      528 => 1.4375, 556 => 1.5, 582 => 1.5625, 610 => 1.625, 638 => 1.6875,
      666 => 1.75, 694 => 1.8125, 722 => 1.875, 750 => 1.9375, 778 => 2.0, 800 => 2.0625
    }
    thresholds.find { |maximum, _| page_count <= maximum }&.last || 2.125
  end
end
