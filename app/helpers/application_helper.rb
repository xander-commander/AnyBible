module ApplicationHelper
  def bible_export_data(bible)
    bible.bible_books.map do |book|
      source_document = book.source_document
      library_text = book.library_text
      {
        title: library_text&.display_title || book.title,
        version: book.version,
        version_label: library_text&.bible_version&.abbreviation.presence || book.version,
        content: book.readable_content,
        pdf_url: source_document.attached? ? rails_blob_path(source_document, disposition: "attachment") : nil,
        filename: source_document.attached? ? source_document.filename.to_s : nil
      }
    end
  end

  def initials_for(user)
    user.display_name.split.first(2).map { |part| part.first }.join.upcase
  end
end
