require "test_helper"

class PrintProofTest < ActiveSupport::TestCase
  test "binding and linen color determine the current Lulu package" do
    proof = PrintProof.new(bible: bibles(:public_bible), page_count: 128, binding_type: "linen_wrap", cover_color: "red")

    assert proof.valid?
    assert_equal "0600X0900.BW.STD.LW.060UC444.MRW", proof.pod_package_id
  end

  test "paperback requires 32 pages while hardcovers allow 24" do
    paperback = PrintProof.new(bible: bibles(:public_bible), page_count: 24, binding_type: "paperback", cover_color: "navy")
    casewrap = PrintProof.new(bible: bibles(:public_bible), page_count: 24, binding_type: "casewrap", cover_color: "navy")

    assert_not paperback.valid?
    assert_includes paperback.errors[:page_count], "must be at least 32 for Paperback"
    assert casewrap.valid?
  end
end
