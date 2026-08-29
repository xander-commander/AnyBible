class AddAdminAndCreateLibraryTexts < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :admin, :boolean, null: false, default: false

    create_table :library_texts do |t|
      t.string :title, null: false
      t.string :version
      t.string :collection, null: false
      t.string :status, null: false, default: "in_progress"
      t.text :notes
      t.text :formatted_text
      t.integer :position, null: false, default: 0
      t.references :uploaded_by, foreign_key: { to_table: :users }
      t.timestamps
    end

    add_index :library_texts, [ :collection, :position ]
    add_index :library_texts, [ :collection, :title ]
  end
end
