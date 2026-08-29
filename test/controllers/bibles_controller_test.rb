require "test_helper"

class BiblesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "public Bible is readable without an account" do
    get bible_url(bibles(:public_bible))
    assert_response :success
    assert_select "h1", "The Open Canon"
    assert_select "[data-export-min-print-pages-value='24']"
    assert_select "[data-export-max-print-pages-value='800']"
    assert_select "[data-export-target='printReadiness']", /Checking page count/
    assert_select "[data-export-target='volumeOrganizer'][hidden]"
    assert_select "[data-export-target='volumeList']", count: 2
  end

  test "private Bible is hidden from strangers" do
    sign_in users(:two)
    get bible_url(bibles(:private_bible))
    assert_response :not_found
  end

  test "owner can create a Bible with ordered books" do
    sign_in users(:one)
    assert_difference("Bible.count") do
      assert_difference("BibleBook.count", 2) do
        post bibles_url, params: {
          bible: {
            title: "A New Shape",
            public: "1",
            bible_books_attributes: {
              "0" => { title: "Mary", version: "King James Version", position: 0, content: "A saying." },
              "1" => { title: "Thomas", version: "King James Version", position: 1, content: "Another saying." }
            }
          }
        }
      end
    end

    created = Bible.order(:created_at).last
    assert_redirected_to edit_bible_url(created)
    assert_equal %w[Mary Thomas], created.bible_books.pluck(:title)
  end

  test "reader can fork a public Bible" do
    sign_in users(:two)
    source = bibles(:public_bible)

    assert_difference("Bible.count") { post fork_bible_url(source) }
    assert_redirected_to edit_bible_url(Bible.order(:created_at).last)
  end
end
