module Lulu
  class ProofOrder
    def initialize(proof:, shipping_address:, contact_email:, interior_url: nil, cover_url: nil, client: Client.new)
      @proof = proof
      @shipping_address = shipping_address
      @contact_email = contact_email
      @interior_url = interior_url
      @cover_url = cover_url
      @client = client
    end

    def quote
      @client.calculate_cost(
        line_items: [{ page_count: @proof.page_count, pod_package_id: @proof.pod_package_id, quantity: 1 }],
        shipping_address: @shipping_address,
        shipping_option: "MAIL"
      )
    end

    def create
      raise Client::Error, "The approved print files are missing." if @interior_url.blank? || @cover_url.blank?

      # Reuse the same references if a network retry reaches Lulu twice. This
      # makes a proof order identifiable and guards against accidental copies.
      reference = @proof.id || "unsaved"
      normalization = {
        cover: { source_url: @cover_url },
        interior: { source_url: @interior_url },
        pod_package_id: @proof.pod_package_id
      }
      if @proof.foil_stamp_allowed?
        normalization[:foil_stamp_title_text] = foil_title if foil_title.present?
        normalization[:foil_stamp_author_text] = foil_author if foil_author.present?
      end
      @client.create_print_job(
        contact_email: @contact_email,
        external_id: "anybible-proof-#{reference}",
        line_items: [{
          external_id: "anybible-proof-line-#{reference}",
          printable_normalization: normalization,
          quantity: 1,
          title: @proof.bible.title
        }],
        production_delay: 120,
        shipping_address: @shipping_address,
        shipping_level: "MAIL"
      )
    end

    private

    def foil_title
      PrintProof.normalize_foil_text(@proof.foil_stamp_title.presence || @proof.bible.title).first(PrintProof::FOIL_STAMP_MAX_LENGTH)
    end

    def foil_author
      PrintProof.normalize_foil_text(@proof.foil_stamp_author).first(PrintProof::FOIL_STAMP_MAX_LENGTH)
    end
  end
end
