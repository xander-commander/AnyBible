require "test_helper"

class PrintProofTest < ActiveSupport::TestCase
  test "binding and linen color determine the current Lulu package" do
    proof = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "linen_wrap", cover_color: "red")

    assert proof.valid?
    assert_equal "0600X0900.BW.STD.LW.060UC444.MRG", proof.pod_package_id
    assert_match(/Red linen/, proof.product_name)
    assert_match(/Gold foil/, proof.product_name)
  end

  test "white uncoated paper selects Lulu's white-paper package for every binding" do
    paperback = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "paperback", cover_color: "navy", paper_type: "white")
    casewrap = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "casewrap", cover_color: "navy", paper_type: "white")
    linen = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "linen_wrap", cover_color: "red", paper_type: "white")

    assert paperback.valid?
    assert casewrap.valid?
    assert linen.valid?
    assert_equal "0600X0900.BW.STD.PB.060UW444.MXX", paperback.pod_package_id
    assert_equal "0600X0900.BW.STD.CW.060UW444.MXX", casewrap.pod_package_id
    assert_equal "0600X0900.BW.STD.LW.060UW444.MRG", linen.pod_package_id
    assert_match(/60# White/, linen.product_name)
  end

  test "paperback requires 32 pages while hardcovers allow 24" do
    paperback = PrintProof.new(bible: bibles(:public_bible), page_count: 24, binding_type: "paperback", cover_color: "navy")
    casewrap = PrintProof.new(bible: bibles(:public_bible), page_count: 24, binding_type: "casewrap", cover_color: "navy")

    assert_not paperback.valid?
    assert_includes paperback.errors[:page_count], "must be at least 32 for Paperback"
    assert casewrap.valid?
  end

  test "glossy finish selects Lulu's glossy package for paperback and casewrap" do
    paperback = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "paperback", cover_color: "navy", cover_finish: "glossy")
    casewrap = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "casewrap", cover_color: "navy", cover_finish: "glossy")

    assert paperback.valid?
    assert casewrap.valid?
    assert_equal "0600X0900.BW.STD.PB.060UC444.GXX", paperback.pod_package_id
    assert_equal "0600X0900.BW.STD.CW.060UC444.GXX", casewrap.pod_package_id
    assert_match(/Glossy/, paperback.product_name)
  end

  test "linen wrap cover finish applies to the dust jacket package" do
    linen = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "linen_wrap", cover_color: "navy", cover_finish: "glossy")

    assert linen.valid?
    assert_equal "0600X0900.BW.STD.LW.060UC444.GNG", linen.pod_package_id
    assert_match(/Gold foil/, linen.product_name)
  end

  test "linen and foil colors both determine the print package" do
    proof = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "linen_wrap", cover_color: "navy", foil_color: "black")

    assert proof.valid?
    assert_equal "0600X0900.BW.STD.LW.060UC444.MNB", proof.pod_package_id
  end

  test "foil spine text is normalized and limited to 42 total characters" do
    proof = PrintProof.new(
      bible: bibles(:public_bible),
      page_count: 128,
      binding_type: "linen_wrap",
      cover_color: "navy",
      foil_stamp_title: "The Letters—of Paul",
      foil_stamp_author: "A" * 24
    )

    assert_not proof.valid?
    assert_equal "THE LETTERS-OF PAUL", proof.foil_stamp_title
    assert_includes proof.errors[:foil_stamp_title], "and author must use 42 characters or fewer in total"
  end

  test "foil spine stamping follows the over-80-page production rule" do
    short = PrintProof.new(bible: bibles(:public_bible), page_count: 80, binding_type: "linen_wrap", cover_color: "navy")
    long = PrintProof.new(bible: bibles(:public_bible), page_count: 81, binding_type: "linen_wrap", cover_color: "navy")

    assert_not short.foil_stamp_allowed?
    assert long.foil_stamp_allowed?
  end
end
