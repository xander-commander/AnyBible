require "test_helper"

class LibraryTextTest < ActiveSupport::TestCase
  test "preserves the Bible version abbreviation casing in a prefixed title" do
    version = BibleVersion.create!(
      name: "King James Version",
      abbreviation: "KJV",
      status: "available"
    )

    book = version.library_texts.create!(
      title: "Kjv 3 John",
      collection: "bible_versions",
      status: "available"
    )

    assert_equal "KJV 3 John", book.title
    assert_equal "3 John", book.display_title
  end
end
