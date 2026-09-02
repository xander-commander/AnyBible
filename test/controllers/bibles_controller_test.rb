require "test_helper"

class BiblesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "explore uses the compact edition shelf" do
    get explore_bibles_url

    assert_response :success
    assert_select ".bible-grid.compact-bible-grid .bible-card", minimum: 1
  end

  test "logo links signed-in users to their library" do
    sign_in users(:one)

    get library_url

    assert_response :success
    assert_select "h1", "Library"
    assert_select "a.wordmark[href='#{library_path}'][aria-label='AnyBible library']", count: 1
    assert_select "a.nav-current[href='#{library_path}'][aria-current='page']", "Library"
  end

  test "old Bible library URLs redirect to the library" do
    sign_in users(:one)

    get legacy_bibles_url
    assert_redirected_to library_url

    get legacy_dashboard_url
    assert_redirected_to library_url
  end

  test "new Bible is public by default" do
    sign_in users(:one)
    version = BibleVersion.create!(name: "Partial KJV", abbreviation: "KJV", status: "in_progress")
    ready_book = version.library_texts.create!(title: "KJV Revelation", collection: "bible_versions", status: "available")
    get new_bible_url
    assert_response :success
    assert_select "input[name='bible[public]'][type='checkbox'][checked]", count: 1
    assert_select "input[type='file']", count: 0
    assert_select ".library-book-option[data-library-text-id='#{ready_book.id}'][aria-pressed='false']", text: /Revelation.*Add/ do
      assert_select "strong", "Revelation"
      assert_select "small", "KJV"
    end
  end

  test "books from a ready Bible version remain available when their old child status is stale" do
    sign_in users(:one)
    version = BibleVersion.create!(name: "Ready Imported KJV", abbreviation: "KJV-80", status: "available")
    genesis = version.library_texts.create!(title: "Genesis", collection: "bible_versions", status: "in_progress")

    get new_bible_url

    assert_response :success
    assert_select ".library-book-option[data-library-text-id='#{genesis.id}']", text: /Genesis/

    assert_difference("Bible.count") do
      post bibles_url, params: {
        bible: {
          title: "Imported Edition",
          bible_books_attributes: {
            "0" => { library_text_id: genesis.id, position: 0 }
          }
        }
      }
    end

    assert_redirected_to bible_url(Bible.order(:created_at).last)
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

  test "public Bible page links to its separate reader and keeps export visible" do
    get bible_url(bibles(:public_bible))
    assert_response :success
    assert_select "h1", "The Open Canon"
    assert_select "#read[data-controller='reader']", count: 0
    assert_select "a[href='#{read_bible_path(bibles(:public_bible))}']", "Read now"
    assert_select "a[href='#export']", "Export"
    assert_select "a[href='#print-proof']", count: 0
    assert_select "[data-export-min-print-pages-value='24']"
    assert_select "[data-export-max-print-pages-value='800']"
    assert_select "[data-export-target='printReadiness'][hidden][aria-hidden='true']", /Checking page count/
    assert_select "[data-export-target='volumeOrganizer'][hidden]"
    assert_select "[data-export-target='volumeGrid']", count: 1
    assert_select "[data-export-target='volumeList']", count: 0
    assert_select "a[data-export-target='pdfButton'][href='#{new_user_session_path}']" do
      assert_select "strong", "Purchase PDF · $9.99"
    end
    assert_select ".export-panel", text: /Print PDF/, count: 0
    assert_select "a[data-export-target='epubButton'][href='#{new_user_session_path}']" do
      assert_select "strong", "Purchase EPUB · $9.99"
    end
    assert_select ".export-panel [data-action='export#pdf']", count: 0
    assert_select ".export-panel [data-action='export#epub']", count: 0
    assert_select ".bulk-upload-overlay[data-export-target='overlay'][hidden]" do
      assert_select ".bulk-upload-spinner", count: 1
      assert_select ".bulk-upload-progress[role='progressbar']", count: 1
      assert_select "[data-export-target='overlayHeading']", "Building your edition"
    end
    assert_includes response.body, '"@pdf-lib/fontkit"'
  end

  test "public Bible reader is available without an account" do
    bible = bibles(:public_bible)

    get read_bible_url(bible)

    assert_response :success
    assert_select "h1", "The Open Canon"
    assert_select "a[href='#{bible_path(bible)}']", /Edition details/
    assert_select "#read[data-controller='reader']"
    assert_select "[data-reader-target='panel']", count: 2
    assert_select "[data-reader-target='panel'][hidden]", count: 0
    assert_select ".reading-text", text: /In the beginning/
    assert_select "[data-reader-target='searchInput'][type='search']", count: 1
    assert_select "button[data-action='reader#decreaseFont']", count: 1
    assert_select "button[data-action='reader#increaseFont']", count: 1
    assert_select "button[data-action='reader#setTheme']", count: 3
    assert_select "button[data-action='reader#toggleFullscreen'][aria-label='Enter full screen']", count: 1
    assert_select "button[data-action='reader#toggleSidebar'][aria-label='Hide book sidebar'][aria-expanded='true']", count: 1
    assert_select "[data-reader-target='layout'] .reader-book-nav[id]", count: 1
    assert_select "[data-reader-target='surface'][data-reader-theme='white']", count: 1
    assert_select ".reading-controls", count: 0
    assert_select "#export", count: 0
  end

  test "reader separates chapters and verses for continuous reading" do
    bible = users(:one).bibles.create!(title: "Readable Edition", public: true)
    bible.bible_books.create!(
      title: "Romans",
      version: "King James Version",
      position: 0,
      content: "ROMANS\n\nCHAPTER 1\n\n1 Paul, a servant of\n\nJesus Christ. 2 Grace to you and peace from God our Father."
    )

    get read_bible_url(bible)

    assert_response :success
    assert_select ".reading-chapter", "Chapter 1"
    assert_select ".reading-verse", count: 2
    assert_select ".reading-verse-number", text: "1"
    assert_select ".reading-verse-number", text: "2"
    assert_select ".reading-verse-text", text: /Paul, a servant of Jesus Christ/
    assert_select ".reading-verse-text", text: /Grace to you/
    assert_select ".reading-prose", count: 0
  end

  test "all-KJV reader omits KJV from prefixed book titles" do
    bible = users(:one).bibles.create!(title: "KJV Collection", public: true)
    bible.bible_books.create!(title: "KJV Psalms", version: "King James Version", position: 0, content: "CHAPTER 1\n\n1 Blessed is the man.")
    bible.bible_books.create!(title: "KJV Matthew", version: "King James Version", position: 1, content: "CHAPTER 1\n\n1 The book of the generation.")

    get read_bible_url(bible)

    assert_response :success
    assert_select ".reading-book > header h2", text: "Psalms", count: 1
    assert_select ".reading-book > header h2", text: "Matthew", count: 1
    assert_select ".reading-book > header h2", text: /KJV/, count: 0
    assert_select ".reader-book-nav strong", text: /KJV/, count: 0
  end

  test "owner gets prominent links to the print-order workflow" do
    sign_in users(:one)

    get bible_url(bibles(:public_bible))

    assert_response :success
    assert_select "a[href='#print-proof']", minimum: 2
    assert_select ".reader-actions a[href='#print-proof']", "Order print copy"
    assert_select ".export-panel form[action='#{bible_digital_purchases_path(bibles(:public_bible))}'] button[data-export-target='pdfButton']", /Purchase PDF.*\$9\.99/
    assert_select ".export-panel form[action='#{bible_digital_purchases_path(bibles(:public_bible))}'] button[data-export-target='epubButton']", /Purchase EPUB.*\$9\.99/
    assert_select ".export-panel a.print-order-link[href='#print-proof']", "Purchase physical copy →"
    assert_select ".export-panel .print-readiness[hidden]", count: 1
    assert_select ".export-panel", text: /Lulu print readiness/, count: 0
    assert_select "fieldset.print-paper-options" do
      assert_select "input[name='proof_paper_type'][value='cream'][checked]", count: 1
      assert_select "input[name='proof_paper_type'][value='white']", count: 1
      assert_select "strong", "60# Cream"
      assert_select "strong", "60# White"
    end
    assert_select "fieldset.print-finish-options" do
      assert_select "input[name='proof_cover_finish'][value='matte'][checked]", count: 1
      assert_select "input[name='proof_cover_finish'][value='glossy']", count: 1
      assert_select "strong", "Matte"
      assert_select "strong", "Glossy"
    end
    assert_select "fieldset.print-finish-options[hidden]", count: 0
    assert_select "fieldset.print-cover-colors[hidden]" do
      assert_select "legend", "Choose the linen color"
    end
  end

  test "a paid digital purchase reveals only that format's download button" do
    sign_in users(:two)
    DigitalPurchase.create!(
      user: users(:two), bible: bibles(:public_bible), file_type: "pdf",
      price_cents: DigitalPurchase::PRICES.fetch("pdf"), currency: "USD", status: "paid", paid_at: Time.current
    )

    get bible_url(bibles(:public_bible))

    assert_response :success
    assert_select "button[data-export-target='pdfButton'][data-action='export#pdf']" do
      assert_select "strong", "Download PDF"
    end
    assert_select "form button[data-export-target='epubButton']", /Purchase EPUB.*\$9\.99/
    assert_select "[data-action='export#epub']", count: 0
  end

  test "reader and export prefer durable formatted text when a source PDF is attached" do
    version = BibleVersion.create!(name: "Print Layout Version", abbreviation: "PLV", status: "available")
    library_text = version.library_texts.create!(
      title: "Genesis",
      collection: "bible_versions",
      status: "available",
      formatted_text: "CHAPTER 1\n\n1 In the beginning."
    )
    library_text.source_file.attach(
      io: StringIO.new("%PDF-1.4\n%%EOF\n"),
      filename: "genesis.pdf",
      content_type: "application/pdf"
    )
    bible = users(:one).bibles.create!(title: "Original Layout", public: true)
    bible.bible_books.create!(library_text: library_text, position: 0)

    get read_bible_url(bible)

    assert_response :success
    assert_select ".reading-text", text: /In the beginning/
    assert_select ".reading-pdf-note", count: 0
    assert_select "iframe.reading-pdf[data-pdf-url]", count: 0

    get bible_url(bible)

    assert_response :success
    export_data = JSON.parse(css_select("script[data-export-target='data']").sole.text)
    assert_equal "Genesis", export_data.sole.fetch("title")
    assert_equal "PLV", export_data.sole.fetch("version_label")
    assert_equal "CHAPTER 1\n\n1 In the beginning.", export_data.sole.fetch("content")
    assert_nil export_data.sole.fetch("pdf_url")
    assert_nil export_data.sole.fetch("filename")
  end

  test "export retains a source PDF without putting a PDF frame in the reader" do
    version = BibleVersion.create!(name: "PDF Only Version", abbreviation: "POV", status: "available")
    library_text = version.library_texts.create!(title: "Jubilees", collection: "bible_versions", status: "available")
    library_text.source_file.attach(
      io: StringIO.new("%PDF-1.4\n%%EOF\n"),
      filename: "jubilees.pdf",
      content_type: "application/pdf"
    )
    bible = users(:one).bibles.create!(title: "PDF Only", public: true)
    bible.bible_books.create!(library_text: library_text, position: 0)

    get read_bible_url(bible)

    assert_response :success
    assert_select ".reading-unavailable", /will not place a PDF viewer/
    assert_select ".reading-pdf-note", count: 0
    assert_select "iframe.reading-pdf", count: 0
    assert_select ".reading-text", count: 0

    get bible_url(bible)

    assert_response :success
    export_data = JSON.parse(css_select("script[data-export-target='data']").sole.text).sole
    assert_match %r{/rails/active_storage/blobs/redirect/}, export_data.fetch("pdf_url")
    assert_equal "jubilees.pdf", export_data.fetch("filename")
  end

  test "private Bible remains protected from other users" do
    sign_in users(:two)
    get bible_url(bibles(:private_bible))
    assert_response :not_found

    get read_bible_url(bibles(:private_bible))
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
    version = BibleVersion.create!(name: "Private KJV", abbreviation: "KJV-P", status: "available")
    revelation = version.library_texts.create!(title: "Revelation", collection: "bible_versions", status: "available")

    assert_difference("Bible.count") do
      post bibles_url, params: {
        bible: {
          title: "Private Study",
          public: "0",
          bible_books_attributes: {
            "1788125987061" => { library_text_id: revelation.id, position: 0 }
          }
        }
      }
    end

    created = Bible.order(:created_at).last
    assert_redirected_to bible_url(created)
    assert_not created.public?
  end

  test "owner cannot create a Bible without choosing a book" do
    sign_in users(:one)

    assert_no_difference("Bible.count") do
      post bibles_url, params: { bible: { title: "Empty Edition" } }
    end

    assert_response :unprocessable_entity
    assert_select ".error-panel", text: /must include at least one book/
  end

  test "owner can change Bible visibility" do
    sign_in users(:one)
    bible = bibles(:public_bible)

    patch bible_url(bible), params: { bible: { title: bible.title, public: "0" } }

    assert_redirected_to edit_bible_url(bible)
    assert_not bible.reload.public?
  end

  test "delete confirmation is rendered inside the application" do
    sign_in users(:one)
    bible = bibles(:public_bible)

    get edit_bible_url(bible)

    assert_response :success
    assert_select "dialog.confirmation-dialog", text: /Delete.*#{Regexp.escape(bible.title)}/
    assert_select "button[data-action='confirmation#open']", "Delete edition"
    assert_select "[data-turbo-confirm]", count: 0
  end
end
