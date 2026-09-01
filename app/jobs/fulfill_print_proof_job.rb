class FulfillPrintProofJob < ApplicationJob
  queue_as :default

  def perform(print_proof_id)
    proof = PrintProof.find(print_proof_id)
    proof.with_lock do
      return if %w[ordering ordered].include?(proof.status)
      raise "Print proof has not been paid" unless proof.paid?
      proof.update!(status: "ordering", fulfillment_error: nil)
    end

    result = Lulu::ProofOrder.new(
      proof:,
      shipping_address: proof.shipping_address,
      contact_email: proof.bible.user.email,
      interior_url: blob_url(proof.interior),
      cover_url: blob_url(proof.cover)
    ).create
    proof.update!(status: "ordered", lulu_print_job_id: result.fetch("id"), fulfillment_error: nil)
  rescue StandardError => error
    proof&.update!(status: "fulfillment_failed", fulfillment_error: error.message) if proof&.paid? && !proof.ordered?
    raise
  end

  private

  def blob_url(attachment)
    Rails.application.routes.url_helpers.rails_blob_url(
      attachment,
      disposition: "attachment",
      host: ENV.fetch("APP_HOST", "https://anybible.onrender.com")
    )
  end
end
