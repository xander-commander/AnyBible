require "test_helper"

class BiblesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "new Bible is public by default" do
    sign_in users(:one)
    version = BibleVersion.create!(name: "Partial KJV", abbreviation: "KJV", status: "in_progress")
    ready_book = version.library_texts.create!(title: "Revelation", collection: "bible_versions", status: "available")
    get new_bible_url
    assert_response :success
    assert_select "input[name='bible[public]'][type='checkbox'][checked]", count: 1
    assert_select "input[type='file']", count: 0
    assert_select ".library-book-option[data-library-text-id='#{ready_book.id}']", text: /Revelation/
  end

  test "user supplied book content is not accepted" do
    sign_in users(:one)

    assert_no_difference("Bible.count") do
      post bibles_url, params: {
        bible: {
          title: "Uploaded by a reader",
          bible_books_attributes: {
            "0" => { title: "My Book", content: "Reader supplied text", position: 0 }
          }
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "public Bible is readable without an account" do
    get bible_url(bibles(:public_bible))
    assert_response :success
    assert_select "h1", "The Open Canon"
    assert_select "#read[data-controller='reader']"
    assert_select "[data-reader-target='panel']", count: 2
    assert_select ".reading-text", text: /In the beginning/
    assert_select "a[href='#export']", "Export"
    assert_select "[data-export-min-print-pages-value='24']"
    assert_select "[data-export-max-print-pages-value='800']"
    assert_select "[data-export-target='printReadiness']", /Checking page count/
    assert_select "[data-export-target='volumeOrganizer'][hidden]"
    assert_select "[data-export-target='volumeList']", count: 2
  end

  test "private Bible remains protected from other users" do
    sign_in users(:two)
    get bible_url(bibles(:private_bible))
    assert_response :not_found
  end

  test "owner can read a private Bible without a share action" do
    sign_in users(:one)
    get bible_url(bibles(:private_bible))
    assert_response :success
    assert_select ".reader-info .eyebrow", text: /Private/
    assert_select "button", text: "Copy share link", count: 0
    assert_select ".reader-actions .badge", text: /only you can read this/
  end

  test "owner can create a Bible with ordered books" do
    sign_in users(:one)
    version = BibleVersion.create!(name: "Test KJV", abbreviation: "KJV", status: "available")
    mary = version.library_texts.create!(title: "Mary", collection: "bible_versions", status: "available", position: 0, formatted_text: "A saying.")
    thomas = version.library_texts.create!(title: "Thomas", collection: "bible_versions", status: "available", position: 1, formatted_text: "Another saying.")
    assert_difference("Bible.count") do
      assert_difference("BibleBook.count", 2) do
        post bibles_url, params: {
          bible: {
            title: "A New Shape",
            bible_books_attributes: {
              "0" => { library_text_id: mary.id, position: 0 },
              "1" => { library_text_id: thomas.id, position: 1 }
            }
          }
        }
      end
    end

    created = Bible.order(:created_at).last
    assert_redirected_to bible_url(created)
    assert created.public?
    assert_equal %w[Mary Thomas], created.bible_books.pluck(:title)
    assert_equal [ mary, thomas ], created.bible_books.map(&:library_text)
  end

  test "reader can fork a public Bible" do
    sign_in users(:two)
    source = bibles(:public_bible)

    assert_difference("Bible.count") { post fork_bible_url(source) }
    copy = Bible.order(:created_at).last
    assert_redirected_to bible_url(copy)
    assert copy.public?
  end

  test "owner can create a private Bible" do
    sign_in users(:one)

    assert_difference("Bible.count") do
      post bibles_url, params: { bible: { title: "Private Study", public: "0" } }
    end

    created = Bible.order(:created_at).last
    assert_redirected_to bible_url(created)
    assert_not created.public?
  end

  test "owner can change Bible visibility" do
    sign_in users(:one)
    bible = bibles(:public_bible)

    patch bible_url(bible), params: { bible: { title: bible.title, public: "0" } }

    assert_redirected_to edit_bible_url(bible)
    assert_not bible.reload.public?
  end
end
