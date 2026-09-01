module ApplicationHelper
  def bible_export_data(bible)
    bible.bible_books.map do |book|
      source_document = book.source_document
      library_text = book.library_text
      use_source_pdf = book.readable_content.blank? && source_document.attached?
      {
        title: library_text&.display_title || book.title,
        version: book.version,
        version_label: library_text&.bible_version&.abbreviation.presence || book.version,
        content: book.readable_content,
        pdf_url: use_source_pdf ? rails_blob_path(source_document, disposition: "attachment") : nil,
        filename: use_source_pdf ? source_document.filename.to_s : nil
      }
    end
  end

  def initials_for(user)
    user.display_name.split.first(2).map { |part| part.first }.join.upcase
  end
end
