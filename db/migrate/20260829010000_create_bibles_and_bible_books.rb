class CreateBiblesAndBibleBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :bibles do |t|
      t.references :user, null: false, foreign_key: true
      t.references :forked_from, foreign_key: { to_table: :bibles }
      t.string :title, null: false
      t.string :slug, null: false
      t.text :description
      t.boolean :public, null: false, default: false
      t.timestamps
    end
    add_index :bibles, :slug, unique: true
    add_index :bibles, [ :public, :updated_at ]

    create_table :bible_books do |t|
      t.references :bible, null: false, foreign_key: true
      t.string :title, null: false
      t.string :version
      t.text :content
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :bible_books, [ :bible_id, :position ]
  end
end
