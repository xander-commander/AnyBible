class AddLibraryTextToBibleBooks < ActiveRecord::Migration[8.1]
  def change
    add_reference :bible_books, :library_text, foreign_key: true
  end
end
