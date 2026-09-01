require "test_helper"

class Lulu::ProofOrderTest < ActiveSupport::TestCase
  class FakeClient
    attr_reader :cost_payload, :job_payload

    def calculate_cost(payload)
      @cost_payload = payload
      { "currency" => "USD", "total_cost_incl_tax" => "12.34" }
    end

    def create_print_job(payload)
      @job_payload = payload
      { "id" => 456, "status" => { "name" => "CREATED" } }
    end
  end

  setup do
    @proof = PrintProof.new(bible: bibles(:public_bible), page_count: 128, pod_package_id: PrintProof::SOFTCOVER_PACKAGE_ID)
    @address = { "name" => "Alex", "street1" => "123 Main", "city" => "LA", "state_code" => "CA", "postcode" => "90001", "country_code" => "US", "phone_number" => "310-555-0100" }
  end

  test "quotes exactly one custom proof copy" do
    client = FakeClient.new
    result = Lulu::ProofOrder.new(proof: @proof, shipping_address: @address, contact_email: "owner@example.com", client:).quote

    assert_equal "12.34", result["total_cost_incl_tax"]
    assert_equal 1, client.cost_payload.dig(:line_items, 0, :quantity)
    assert_equal 128, client.cost_payload.dig(:line_items, 0, :page_count)
    assert_equal "MAIL", client.cost_payload[:shipping_option]
  end

  test "creates a job with the approved unique PDF URLs and a two-hour production delay" do
    client = FakeClient.new
    result = Lulu::ProofOrder.new(
      proof: @proof,
      shipping_address: @address,
      contact_email: "owner@example.com",
      interior_url: "https://anybible.test/interior.pdf",
      cover_url: "https://anybible.test/cover.pdf",
      client:
    ).create

    assert_equal 456, result["id"]
    assert_equal "The Open Canon", client.job_payload.dig(:line_items, 0, :title)
    assert_equal "https://anybible.test/interior.pdf", client.job_payload.dig(:line_items, 0, :printable_normalization, :interior, :source_url)
    assert_equal "https://anybible.test/cover.pdf", client.job_payload.dig(:line_items, 0, :printable_normalization, :cover, :source_url)
    assert_equal 120, client.job_payload[:production_delay]
    assert_equal "anybible-proof-unsaved", client.job_payload[:external_id]
  end

  test "linen wrap includes a Lulu-compatible foil spine title" do
    client = FakeClient.new
    @proof.binding_type = "linen_wrap"
    @proof.cover_color = "navy"
    @proof.foil_color = "gold"
    @proof.foil_stamp_title = "The Letters of Paul"
    @proof.foil_stamp_author = "AnyBible"
    @proof.valid?

    Lulu::ProofOrder.new(
      proof: @proof,
      shipping_address: @address,
      contact_email: "owner@example.com",
      interior_url: "https://anybible.test/interior.pdf",
      cover_url: "https://anybible.test/cover.pdf",
      client:
    ).create

    normalization = client.job_payload.dig(:line_items, 0, :printable_normalization)
    assert_equal "0600X0900.BW.STD.LW.060UC444.MNG", normalization[:pod_package_id]
    assert_equal "THE LETTERS OF PAUL", normalization[:foil_stamp_title_text]
    assert_equal "ANYBIBLE", normalization[:foil_stamp_author_text]
  end

  test "linen wrap omits foil spine text at 80 pages" do
    client = FakeClient.new
    @proof.assign_attributes(binding_type: "linen_wrap", cover_color: "navy", foil_color: "gold", page_count: 80, foil_stamp_title: "Short Bible")
    @proof.valid?

    Lulu::ProofOrder.new(
      proof: @proof,
      shipping_address: @address,
      contact_email: "owner@example.com",
      interior_url: "https://anybible.test/interior.pdf",
      cover_url: "https://anybible.test/cover.pdf",
      client:
    ).create

    normalization = client.job_payload.dig(:line_items, 0, :printable_normalization)
    assert_not normalization.key?(:foil_stamp_title_text)
    assert_not normalization.key?(:foil_stamp_author_text)
  end
end
