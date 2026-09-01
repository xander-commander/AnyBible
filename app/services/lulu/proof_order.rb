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
      if @proof.linen_wrap?
        normalization[:foil_stamp_title_text] = foil_title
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
      @proof.bible.title.to_s.upcase
        .tr("—–", "--")
        .gsub(/[^A-Z0-9 ;',.\/!`^&*()~+:?\"-]/, "")
        .squish
        .first(42)
        .presence || "CUSTOM BIBLE"
    end
  end
end
