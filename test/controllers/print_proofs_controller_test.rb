require "test_helper"

class PrintProofsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    @bible = bibles(:public_bible)
    sign_in @user
  end

  test "owner uploads a unique interior and cover ready for pricing without creating an order" do
    assert_difference("PrintProof.count") do
      with_pdf_uploads do |interior, cover|
        post bible_print_proof_url(@bible), params: {
          page_count: 128,
          binding_type: "casewrap",
          cover_color: "green",
          paper_type: "white",
          cover_finish: "glossy",
          interior:,
          cover:
        }
      end
    end

    assert_response :created
    proof = @bible.reload.print_proof
    assert_equal "approved", proof.status
    assert proof.approved?
    assert_equal 128, proof.page_count
    assert_equal "casewrap", proof.binding_type
    assert_equal "navy", proof.cover_color
    assert_equal "gold", proof.foil_color
    assert_equal "", proof.foil_stamp_title
    assert_equal "", proof.foil_stamp_author
    assert_equal "white", proof.paper_type
    assert_equal "glossy", proof.cover_finish
    assert_equal "0600X0900.BW.STD.CW.060UW444.GXX", proof.pod_package_id
    assert proof.interior.attached?
    assert proof.cover.attached?
    assert proof.approved_at.present?
  end

  test "only linen wrap retains a selected cloth color" do
    with_pdf_uploads do |interior, cover|
      post bible_print_proof_url(@bible), params: {
        page_count: 128,
        binding_type: "linen_wrap",
        cover_color: "green",
        paper_type: "cream",
        cover_finish: "glossy",
        foil_color: "gold",
        foil_stamp_title: "The Letters of Paul",
        foil_stamp_author: "AnyBible",
        interior:,
        cover:
      }
    end

    proof = @bible.reload.print_proof
    assert_equal "green", proof.cover_color
    assert_equal "glossy", proof.cover_finish
    assert_equal "gold", proof.foil_color
    assert_equal "THE LETTERS OF PAUL", proof.foil_stamp_title
    assert_equal "ANYBIBLE", proof.foil_stamp_author
    assert_equal "0600X0900.BW.STD.LW.060UC444.GFG", proof.pod_package_id
    assert_match(/Green linen/, proof.product_name)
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

  test "local linen wrap dimensions include Lulu dust jacket flaps and bleed" do
    dimensions = PrintProofsController.new.send(:local_cover_dimensions, 144, "linen_wrap")

    assert_equal({ "width" => 1467.0, "height" => 702.0, "unit" => "pt" }, dimensions)
  end

  test "local linen wrap dimensions match the supplied 111 page Lulu cover template" do
    dimensions = PrintProofsController.new.send(:local_cover_dimensions, 111, "linen_wrap")

    assert_equal({ "width" => 1458.0, "height" => 702.0, "unit" => "pt" }, dimensions)
  end

  test "local casewrap dimensions include Lulu hardcover wrap area" do
    dimensions = PrintProofsController.new.send(:local_cover_dimensions, 144, "casewrap")

    assert_equal({ "width" => 1035.0, "height" => 774.0, "unit" => "pt" }, dimensions)
  end

  test "cover spine grows with final page count" do
    thin_spine = Lulu::UsTradeTemplate.spine_width_points(84, "linen_wrap")
    medium_spine = Lulu::UsTradeTemplate.spine_width_points(334, "linen_wrap")
    thick_spine = Lulu::UsTradeTemplate.spine_width_points(778, "linen_wrap")

    assert_operator medium_spine, :>, thin_spine
    assert_operator thick_spine, :>, medium_spine
  end

  test "customer errors never identify the production provider" do
    error = Lulu::Client::Error.new("Lulu rejected the request")

    assert_equal "We couldn't complete that print request. Please try again.", PrintProofsController.new.send(:customer_error_message, error)
  end

  test "print orders cannot be quoted outside the United States" do
    proof = create_proof
    proof.update!(approved_at: Time.current, status: "approved")

    post quote_bible_print_proof_url(@bible), params: { shipping_address: valid_address.merge(country_code: "GB") }

    assert_redirected_to bible_url(@bible, anchor: "print-proof")
    assert_match(/only in the United States/, flash[:alert])
    assert_equal "approved", proof.reload.status
  end

  test "print orders accept Alaska and Hawaii" do
    controller = PrintProofsController.new

    %w[AK HI].each do |state_code|
      assert_nothing_raised do
        controller.send(:enforce_shipping_region!, { "country_code" => "US", "state_code" => state_code })
      end
    end
  end

  test "print orders reject territories and the District of Columbia" do
    controller = PrintProofsController.new

    %w[PR GU VI AS MP DC].each do |region_code|
      error = assert_raises(Lulu::Client::Error) do
        controller.send(:enforce_shipping_region!, { "country_code" => "US", "state_code" => region_code })
      end
      assert_match(/only in the 50 U.S. states/, error.message)
    end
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

  test "checkout uses only the server-stored retail price and redirects to Stripe" do
    proof = create_proof
    proof.update!(approved_at: Time.current, status: "quoted", shipping_address: valid_address, quoted_cost: { "total_cost_incl_tax" => "12.34" }, lulu_cost_cents: 1234, retail_price_cents: 1605, currency: "USD", markup_percent: 30)
    session = Struct.new(:id, :url).new("cs_test_123", "https://checkout.stripe.com/c/pay/test")
    checkout = Object.new
    checkout.define_singleton_method(:create_or_resume) { |_existing_session_id| session }

    original_new = Payments::StripeCheckout.method(:new)
    Payments::StripeCheckout.define_singleton_method(:new) { |**| checkout }
    begin
      post checkout_bible_print_proof_url(@bible), params: { retail_price_cents: 1 }
    ensure
      Payments::StripeCheckout.define_singleton_method(:new, original_new)
    end

    assert_response :see_other
    assert_redirected_to session.url
    assert_equal "payment_pending", proof.reload.status
    assert_equal "cs_test_123", proof.stripe_checkout_session_id
    assert_equal 1605, proof.retail_price_cents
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
    interior = Tempfile.new([ "interior", ".pdf" ])
    cover = Tempfile.new([ "cover", ".pdf" ])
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
