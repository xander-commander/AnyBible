class PreventDuplicateLibraryBooks < ActiveRecord::Migration[8.1]
  def change
    add_index :bible_books, [ :bible_id, :library_text_id ], unique: true, where: "library_text_id IS NOT NULL"
  end
end
