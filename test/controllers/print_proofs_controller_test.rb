require "test_helper"

class PrintProofsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    @bible = bibles(:public_bible)
    sign_in @user
  end

  test "owner uploads a unique interior and cover as a draft without creating an order" do
    assert_difference("PrintProof.count") do
      with_pdf_uploads do |interior, cover|
        post bible_print_proof_url(@bible), params: {
          page_count: 128,
          binding_type: "linen_wrap",
          cover_color: "green",
          interior:,
          cover:
        }
      end
    end

    assert_response :created
    proof = @bible.reload.print_proof
    assert_equal "draft", proof.status
    assert_equal 128, proof.page_count
    assert_equal "linen_wrap", proof.binding_type
    assert_equal "green", proof.cover_color
    assert_equal "0600X0900.BW.STD.LW.060UC444.MFW", proof.pod_package_id
    assert proof.interior.attached?
    assert proof.cover.attached?
    assert_nil proof.approved_at
  end

  test "owner must approve the generated files before pricing" do
    proof = create_proof

    patch approve_bible_print_proof_url(@bible)

    assert_redirected_to bible_url(@bible, anchor: "print-proof")
    assert proof.reload.approved?
    assert_equal "approved", proof.status
  end

  test "paperback cover dimensions enforce Lulu's 32 page minimum" do
    get cover_dimensions_bible_print_proof_url(@bible), params: { page_count: 24, binding_type: "paperback", cover_color: "navy" }, as: :json

    assert_response :unprocessable_entity
    assert_equal "This edition is 24 pages; Paperback accepts 32–800 pages.", response.parsed_body["error"]
  end

  test "KJV proof orders cannot be quoted for a UK destination" do
    proof = create_proof
    proof.update!(approved_at: Time.current, status: "approved")

    post quote_bible_print_proof_url(@bible), params: { shipping_address: valid_address.merge(country_code: "GB") }

    assert_redirected_to bible_url(@bible, anchor: "print-proof")
    assert_match(/cannot be shipped to the United Kingdom/, flash[:alert])
    assert_equal "approved", proof.reload.status
  end

  test "another user cannot replace an owner's proof" do
    sign_out @user
    sign_in users(:two)

    with_pdf_uploads do |interior, cover|
      post bible_print_proof_url(@bible), params: {
        page_count: 128,
        binding_type: "casewrap",
        cover_color: "navy",
        interior:,
        cover:
      }
    end

    assert_response :not_found
  end

  test "order endpoint requires the explicit proof-page confirmation" do
    proof = create_proof
    proof.update!(approved_at: Time.current, status: "quoted", shipping_address: valid_address, quoted_cost: { "total_cost_incl_tax" => "12.34" })

    post order_bible_print_proof_url(@bible)

    assert_redirected_to bible_url(@bible, anchor: "print-proof")
    assert_match(/Confirm the final Lulu order/, flash[:alert])
    assert_equal "quoted", proof.reload.status
  end

  private

  def create_proof
    proof = @bible.create_print_proof!(page_count: 128, binding_type: "paperback", cover_color: "navy")
    proof.interior.attach(io: StringIO.new("%PDF-1.4 interior"), filename: "interior.pdf", content_type: "application/pdf")
    proof.cover.attach(io: StringIO.new("%PDF-1.4 cover"), filename: "cover.pdf", content_type: "application/pdf")
    proof
  end

  def valid_address
    {
      name: "Alex Reader",
      street1: "123 Main Street",
      city: "Los Angeles",
      state_code: "CA",
      postcode: "90001",
      country_code: "US",
      phone_number: "310-555-0100"
    }
  end

  def with_pdf_uploads
    interior = Tempfile.new(["interior", ".pdf"])
    cover = Tempfile.new(["cover", ".pdf"])
    interior.binmode
    cover.binmode
    interior.write("%PDF-1.4 interior")
    cover.write("%PDF-1.4 cover")
    interior.rewind
    cover.rewind
    yield Rack::Test::UploadedFile.new(interior.path, "application/pdf", true, original_filename: "interior.pdf"),
      Rack::Test::UploadedFile.new(cover.path, "application/pdf", true, original_filename: "cover.pdf")
  ensure
    interior&.close!
    cover&.close!
  end
end
