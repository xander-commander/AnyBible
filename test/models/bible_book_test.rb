require "test_helper"

class BibleBookTest < ActiveSupport::TestCase
  test "readable Psalms omit superscriptions from every chapter" do
    book = BibleBook.new(
      title: "KJV Psalms",
      content: <<~TEXT
        PSALMS

        CHAPTER 1

        A Psalm of David.

        1 Blessed is the man.

        CHAPTER 2

        To the chief Musician, A Psalm of David.

        1 Why do the heathen rage?
      TEXT
    )

    assert_equal <<~TEXT, book.readable_content
      PSALMS

      CHAPTER 1

      1 Blessed is the man.

      CHAPTER 2

      1 Why do the heathen rage?
    TEXT
  end

  test "non-Psalms prose before verse one is preserved" do
    book = BibleBook.new(title: "KJV Matthew", content: "CHAPTER 1\n\nThe Gospel According to Matthew.\n\n1 The book of the generation.")

    assert_includes book.readable_content, "The Gospel According to Matthew."
  end

  test "a Psalm chapter without verse one is preserved instead of consuming the next chapter" do
    content = "CHAPTER 1\n\nA Psalm of David.\n\n2 A later verse.\n\nCHAPTER 2\n\nA Psalm of David.\n\n1 A first verse."
    book = BibleBook.new(title: "Psalms", content:)

    assert_includes book.readable_content, "CHAPTER 1\n\nA Psalm of David.\n\n2 A later verse."
    assert_not_includes book.readable_content, "CHAPTER 2\n\nA Psalm of David."
    assert_includes book.readable_content, "CHAPTER 2\n\n1 A first verse."
  end

  test "an inline superscription is removed without removing verse one" do
    book = BibleBook.new(title: "Psalms", content: "CHAPTER 4\n\nTo the chief Musician, A Psalm of David. 1 Hear me when I call.")

    assert_equal "CHAPTER 4\n\n1 Hear me when I call.", book.readable_content
  end
end
