require "test_helper"

class BibleVersionTest < ActiveSupport::TestCase
  test "a Bible book belongs to a created version" do
    version = BibleVersion.create!(name: "King James Version", abbreviation: "KJV")
    book = version.library_texts.create!(title: "Esther", collection: "bible_versions", status: "available", position: 17)

    assert_equal version, book.bible_version
    assert_includes version.library_texts, book
  end

  test "a flat Bible book without a version is invalid" do
    book = LibraryText.new(title: "Esther", collection: "bible_versions", status: "available", position: 17)

    assert_not book.valid?
    assert_includes book.errors[:bible_version], "must be selected"
  end
end
