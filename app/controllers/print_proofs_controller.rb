class PrintProofsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_bible
  before_action :ensure_owner!
  before_action :set_proof, except: %i[create cover_dimensions]

  def cover_dimensions
    page_count = Integer(params[:page_count])
    binding_type = params[:binding_type].to_s
    cover_color = params[:cover_color].to_s
    package_id = PrintProof.package_id_for(binding_type, cover_color)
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
      "minimum_pages" => minimum_pages,
      "maximum_pages" => 800
    )
  rescue ArgumentError, KeyError
    render json: { error: "Choose a supported binding and cover color." }, status: :unprocessable_entity
  rescue Lulu::Client::Error => error
    render json: { error: error.message }, status: :bad_gateway
  end

  def create
    @proof = @bible.print_proof || @bible.build_print_proof
    @proof.assign_attributes(proof_params.merge(status: "draft", approved_at: nil, shipping_address: {}, quoted_cost: {}, lulu_print_job_id: nil))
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
    params.permit(:page_count, :binding_type, :cover_color, :interior, :cover, :bible_slug).slice(:page_count, :binding_type, :cover_color)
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
  def local_cover_dimensions(page_count, binding_type)
    if binding_type == "paperback"
      spine_width = ((page_count / 444.0) + 0.06) * 72
      { "width" => (432 * 2 + 18 + spine_width).round(3), "height" => 666.0, "unit" => "pt" }
    else
      spine_width = hardcover_spine_width(page_count) * 72
      { "width" => (2 * (432 + 54) + spine_width).round(3), "height" => 756.0, "unit" => "pt" }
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
