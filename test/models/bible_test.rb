require "test_helper"

class BibleTest < ActiveSupport::TestCase
  test "generates a unique slug" do
    first = users(:one).bibles.create!(title: "My Canon")
    second = users(:one).bibles.create!(title: "My Canon")

    assert_equal "my-canon", first.slug
    assert_equal "my-canon-2", second.slug
  end

  test "fork copies books and keeps lineage" do
    source = bibles(:public_bible)
    source.bible_books.first.source_file.attach(
      io: StringIO.new("%PDF-1.4\n%%EOF"),
      filename: "genesis.pdf",
      content_type: "application/pdf"
    )
    copy = source.fork_for(users(:two))

    assert_equal source, copy.forked_from
    assert_equal users(:two), copy.user
    assert_not copy.public?
    assert_equal source.bible_books.pluck(:title), copy.bible_books.pluck(:title)
    assert copy.bible_books.first.source_file.attached?
    assert_not_equal source.bible_books.first.source_file.blob_id, copy.bible_books.first.source_file.blob_id
  end
end
