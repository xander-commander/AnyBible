require "securerandom"

module Lulu
  class SandboxDemo
    INTERIOR_URL = "https://www.dropbox.com/s/r20orb8umqjzav9/lulu_trade_interior_template-32.pdf?dl=1&raw=1".freeze
    COVER_URL = "https://www.dropbox.com/s/7bv6mg2tj0h3l0r/lulu_trade_perfect_template.pdf?dl=1&raw=1".freeze
    POD_PACKAGE_ID = "0600X0900.BW.STD.PB.060UW444.MXX".freeze

    def initialize(title:, client: Client.new)
      @title = title.to_s.strip
      @client = client
    end

    def call
      raise Client::Error, "Demo jobs can only be created in Lulu’s sandbox." unless @client.sandbox?
      raise Client::Error, "A Bible title is required for the Lulu book." if @title.blank?

      @client.create_print_job(payload)
    end

    def payload
      reference = SecureRandom.uuid
      {
        contact_email: "sandbox-test@anybible.app",
        external_id: "anybible-sandbox-#{reference}",
        line_items: [
          {
            external_id: "demo-book-#{reference}",
            printable_normalization: {
              cover: { source_url: COVER_URL },
              interior: { source_url: INTERIOR_URL },
              pod_package_id: POD_PACKAGE_ID
            },
            quantity: 1,
            title: @title
          }
        ],
        production_delay: 120,
        shipping_address: {
          city: "Lübeck",
          country_code: "GB",
          name: "Lulu Sandbox Test",
          phone_number: "844-212-0689",
          postcode: "PO1 3AX",
          state_code: "",
          street1: "Holstenstr. 48"
        },
        shipping_level: "MAIL"
      }
    end
  end
end
