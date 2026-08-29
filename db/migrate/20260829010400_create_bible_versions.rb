class CreateBibleVersions < ActiveRecord::Migration[8.1]
  def up
    create_table :bible_versions do |t|
      t.string :name, null: false
      t.string :abbreviation
      t.string :status, null: false, default: "in_progress"
      t.text :notes
      t.integer :position, null: false, default: 0
      t.references :uploaded_by, foreign_key: { to_table: :users }
      t.timestamps
    end

    add_index :bible_versions, :name, unique: true
    add_index :bible_versions, [ :position, :name ]
    add_reference :library_texts, :bible_version, foreign_key: true

    execute <<~SQL.squish
      INSERT INTO bible_versions (name, status, position, created_at, updated_at)
      SELECT DISTINCT COALESCE(NULLIF(TRIM(version), ''), 'Imported Bible Version'),
             'in_progress', 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      FROM library_texts
      WHERE collection = 'bible_versions'
      ON CONFLICT (name) DO NOTHING
    SQL

    execute <<~SQL.squish
      UPDATE library_texts
      SET bible_version_id = bible_versions.id
      FROM bible_versions
      WHERE library_texts.collection = 'bible_versions'
        AND bible_versions.name = COALESCE(NULLIF(TRIM(library_texts.version), ''), 'Imported Bible Version')
    SQL
  end

  def down
    remove_reference :library_texts, :bible_version, foreign_key: true
    drop_table :bible_versions
  end
end
