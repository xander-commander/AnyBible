require "test_helper"
require "tempfile"
require "zip"

class Admin::LibraryTextsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "anonymous visitor is sent to login" do
    get admin_root_url

    assert_redirected_to new_user_session_url
  end

  test "ordinary user cannot access admin library" do
    sign_in users(:one)

    get admin_root_url
    assert_response :not_found
  end

  test "administrator can view library shelves" do
    sign_in users(:admin)

    get admin_root_url
    assert_response :success
    assert_select ".admin-shelf", LibraryText::COLLECTIONS.size
    assert_select "a", "+ Add Bible version"
  end

  test "administrator creates a Bible version before uploading its books" do
    sign_in users(:admin)

    assert_difference("BibleVersion.count") do
      post admin_bible_versions_url, params: {
        bible_version: { name: "King James Version", abbreviation: "KJV", status: "available", position: 1 }
      }
    end

    version = BibleVersion.order(:created_at).last
    assert_redirected_to admin_bible_version_url(version)

    assert_difference("LibraryText.count") do
      post admin_bible_version_library_texts_url(version), params: {
        library_text: {
          title: "Esther",
          status: "available",
          position: 17
        }
      }
    end

    book = LibraryText.order(:created_at).last
    assert_redirected_to admin_bible_version_url(version)
    assert_equal version, book.bible_version
    assert_equal "bible_versions", book.collection
    assert_equal "King James Version", book.version
  end

  test "bulk uploader waits for a folder or ZIP selection" do
    sign_in users(:admin)
    version = BibleVersion.create!(name: "Upload UI Version", status: "in_progress", position: 1)

    get admin_bible_version_url(version)

    assert_response :success
    assert_select "form[data-controller='bulk-upload']"
    assert_select "label.bulk-picker-folder[for='bulk_folder_books']", "Choose PDF folder"
    assert_select "input[type='file'][name='folder_books[]'][webkitdirectory]"
    assert_select "label.bulk-picker-zip[for='bulk_archive']", "Choose ZIP file"
    assert_select "input[type='file'][name='archive'][accept*='.zip']"
    assert_select "input[type='submit'][data-bulk-upload-target='submit'][disabled][value='Select a folder or ZIP first']"
    assert_select "[data-bulk-upload-target='overlay'][role='status'][hidden]" do
      assert_select ".bulk-upload-spinner"
      assert_select "h2", "Uploading your Bible"
      assert_select "[role='progressbar'][aria-label='Upload in progress']"
    end
  end

  test "Bible version deletion uses an in-app confirmation and returns to the library" do
    sign_in users(:admin)
    version = BibleVersion.create!(name: "Delete Me Version", status: "in_progress", position: 1)
    book = version.library_texts.create!(
      title: "Genesis",
      collection: "bible_versions",
      status: "in_progress",
      uploaded_by: users(:admin)
    )
    book.source_file.attach(
      io: StringIO.new("%PDF-1.4\n%%EOF\n"),
      filename: "genesis.pdf",
      content_type: "application/pdf"
    )

    get admin_bible_version_url(version)

    assert_response :success
    assert_select "dialog.confirmation-dialog", text: /Delete.*Delete Me Version/
    assert_select "button[data-action='confirmation#open']", "Delete version"
    assert_select ".danger-zone[data-controller='confirmation'][data-action='submit->confirmation#submit']"
    assert_select "[data-confirmation-target='overlay'][role='status'][aria-label='Bible version deletion in progress'][hidden]" do
      assert_select ".version-delete-loading-square"
      assert_select "h2", "Deleting Bible version"
      assert_select "p", /Delete Me Version/
    end
    assert_select "[data-turbo-confirm]", count: 0

    original_queue_adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :inline
    assert_difference([ "BibleVersion.count", "LibraryText.count", "ActiveStorage::Attachment.count", "ActiveStorage::Blob.count" ], -1) do
      delete admin_bible_version_url(version)
    end

    assert_response :see_other
    assert_redirected_to admin_root_url
    follow_redirect!
    assert_response :success
    assert_select ".flash", /Delete Me Version.*removed/
  ensure
    ActiveJob::Base.queue_adapter = original_queue_adapter if original_queue_adapter
  end

  test "administrator can bulk upload a folder of numbered PDF books" do
    sign_in users(:admin)
    version = BibleVersion.create!(name: "Folder Version", status: "available", position: 1)
    with_uploaded_pdf("01 Genesis.pdf") do |genesis|
      with_uploaded_pdf("02_Exodus.pdf") do |exodus|
        assert_difference("LibraryText.count", 2) do
          post bulk_upload_admin_bible_version_url(version), params: { folder_books: [ genesis, exodus ] }
        end
      end
    end

    assert_redirected_to admin_bible_version_url(version)
    assert_equal [ "Genesis", "Exodus" ], version.library_texts.order(:position).pluck(:title)
    assert_equal [ 1, 2 ], version.library_texts.order(:position).pluck(:position)
    assert_equal [ "available" ], version.library_texts.unscope(:order).distinct.pluck(:status)
    assert version.library_texts.all? { |book| book.source_file.attached? }

    get admin_bible_version_url(version)
    assert_select ".admin-text-list .badge", count: 0
  end

  test "administrator can bulk upload PDF books from a ZIP" do
    sign_in users(:admin)
    version = BibleVersion.create!(name: "ZIP Version", status: "in_progress", position: 1)
    with_uploaded_zip(
      "Bible/01 Genesis.pdf" => "%PDF-1.4\n",
      "Bible/02 Exodus.pdf" => "%PDF-1.4\n",
      "Bible/notes.txt" => "not a book"
    ) do |archive|
      assert_difference("LibraryText.count", 2) do
        post bulk_upload_admin_bible_version_url(version), params: { archive: archive }
      end
    end

    assert_redirected_to admin_bible_version_url(version)
    assert_equal [ "Genesis", "Exodus" ], version.library_texts.order(:position).pluck(:title)
  end

  test "bulk uploader preserves the configured version abbreviation casing in every book title" do
    sign_in users(:admin)
    version = BibleVersion.create!(
      name: "King James Version",
      abbreviation: "KJV",
      status: "available",
      position: 1
    )

    with_uploaded_pdf("78-kjv-3-john.pdf") do |book|
      assert_difference("LibraryText.count") do
        post bulk_upload_admin_bible_version_url(version), params: { folder_books: [ book ] }
      end
    end

    assert_equal "KJV 3 John", version.library_texts.sole.title
  end

  test "administrator can save an individual text" do
    sign_in users(:admin)

    assert_difference("LibraryText.count") do
      post admin_library_texts_url, params: {
        library_text: {
          title: "Didache",
          version: "Public domain source",
          collection: "early_church",
          status: "in_progress",
          notes: "Formatting underway.",
          formatted_text: "The teaching of the Lord.",
          position: 1
        }
      }
    end

    text = LibraryText.order(:created_at).last
    assert_redirected_to admin_library_text_url(text)
    assert_equal users(:admin), text.uploaded_by
  end


  private

  def with_uploaded_pdf(filename)
    Tempfile.create([ "bulk-book", ".pdf" ]) do |tempfile|
      tempfile.binmode
      tempfile.write("%PDF-1.4\n")
      tempfile.rewind
      yield Rack::Test::UploadedFile.new(tempfile.path, "application/pdf", true, original_filename: filename)
    end
  end

  def with_uploaded_zip(entries)
    Tempfile.create([ "bulk-bible", ".zip" ]) do |tempfile|
      tempfile.close
      Zip::File.open(tempfile.path, create: true) do |zip|
        entries.each { |name, contents| zip.get_output_stream(name) { |stream| stream.write(contents) } }
      end
      yield Rack::Test::UploadedFile.new(tempfile.path, "application/zip", true, original_filename: "bible.zip")
    end
  end
end
