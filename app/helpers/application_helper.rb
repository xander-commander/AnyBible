module ApplicationHelper
  def bible_export_data(bible)
    bible.bible_books.map do |book|
      {
        title: book.title,
        version: book.version,
        content: book.content,
        pdf_url: book.source_file.attached? ? rails_blob_path(book.source_file, disposition: "attachment") : nil,
        filename: book.source_file.attached? ? book.source_file.filename.to_s : nil
      }
    end
  end

  def initials_for(user)
    user.display_name.split.first(2).map { |part| part.first }.join.upcase
  end
end
