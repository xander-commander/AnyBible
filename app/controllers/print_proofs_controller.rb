class PrintProofsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_bible
  before_action :ensure_owner!
  before_action :set_proof, except: %i[create cover_dimensions]

  def cover_dimensions
    page_count = Integer(params[:page_count])
    package_id = params[:pod_package_id].to_s
    raise ActionController::BadRequest unless PrintProof::PRODUCTS.key?(package_id) && page_count.between?(24, 800)

    dimensions = if Lulu::Client.configured?
      Lulu::Client.new.cover_dimensions(pod_package_id: package_id, page_count:, unit: "pt")
    elsif Rails.env.development?
      local_cover_dimensions(page_count)
    else
      raise Lulu::Client::Error, "Lulu API credentials are not configured."
    end
    render json: dimensions.slice("width", "height", "unit")
  rescue ArgumentError
    head :unprocessable_entity
  rescue Lulu::Client::Error => error
    render json: { error: error.message }, status: :bad_gateway
  end

  def create
    @proof = @bible.print_proof || @bible.build_print_proof
    @proof.assign_attributes(proof_params.merge(status: "draft", approved_at: nil, shipping_address: {}, quoted_cost: {}, lulu_print_job_id: nil))
    @proof.interior.attach(params.require(:interior))
    @proof.cover.attach(params.require(:cover))

    if @proof.save
      render json: { redirect_url: bible_path(@bible, anchor: "print-proof") }, status: :created
    else
      render json: { error: @proof.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  def approve
    unless @proof.interior.attached? && @proof.cover.attached?
      redirect_to bible_path(@bible, anchor: "print-proof"), alert: "Generate both print files before approving the proof."
      return
    end

    @proof.update!(approved_at: Time.current, status: "approved", quoted_cost: {})
    redirect_to bible_path(@bible, anchor: "print-proof"), notice: "Cover and interior approved. Enter the shipping address to see the exact Lulu total."
  end

  def quote
    require_approved_proof!
    address = normalized_shipping_address
    enforce_kjv_shipping!(address)
    quote = Lulu::ProofOrder.new(proof: @proof, shipping_address: address, contact_email: current_user.email).quote
    @proof.update!(shipping_address: address, quoted_cost: quote, status: "quoted")
    redirect_to bible_path(@bible, anchor: "print-proof"), notice: "Lulu returned the proof-order total. Review it before creating the order."
  rescue Lulu::Client::Error, ActionController::ParameterMissing => error
    redirect_to bible_path(@bible, anchor: "print-proof"), alert: error.message
  end

  def order
    raise Lulu::Client::Error, "Confirm the final Lulu order from the proof page." unless params[:confirmation] == "CREATE_PROOF_ORDER"

    @proof.with_lock do
      raise Lulu::Client::Error, "Calculate a fresh Lulu total before creating the order." unless @proof.quoted?
      raise Lulu::Client::Error, "The Lulu total is more than 30 minutes old. Refresh it before ordering." if @proof.updated_at < 30.minutes.ago
      enforce_kjv_shipping!(@proof.shipping_address)
      @proof.update!(status: "ordering")
    end

    result = Lulu::ProofOrder.new(
      proof: @proof,
      shipping_address: @proof.shipping_address,
      contact_email: current_user.email,
      interior_url: rails_blob_url(@proof.interior, disposition: "attachment"),
      cover_url: rails_blob_url(@proof.cover, disposition: "attachment")
    ).create
    @proof.update!(status: "ordered", lulu_print_job_id: result.fetch("id"))
    redirect_to bible_path(@bible, anchor: "print-proof"), notice: "Lulu print job ##{result.fetch("id")} was created. Check Lulu for validation and payment status."
  rescue Lulu::Client::Error, KeyError => error
    @proof.update!(status: "quoted") if @proof&.status == "ordering"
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
    params.permit(:page_count, :pod_package_id, :interior, :cover, :bible_slug).slice(:page_count, :pod_package_id)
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

  def enforce_kjv_shipping!(address)
    return unless @bible.contains_kjv? && %w[GB UK].include?(address["country_code"].to_s.upcase)

    raise Lulu::Client::Error, "KJV print orders cannot be shipped to the United Kingdom."
  end

  # Lulu supplies the production dimensions. This approximation exists only so
  # local development can render a visual proof without storing API credentials.
  def local_cover_dimensions(page_count)
    paper_caliper_in = 0.00225
    spine_width = page_count * paper_caliper_in * 72
    { "width" => (432 * 2 + 18 + spine_width).round(3), "height" => 666.0, "unit" => "pt" }
  end
end
