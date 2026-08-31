class NormalizeKjvLibraryTextTitles < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE library_texts
      SET title = 'KJV' || SUBSTR(title, 4),
          updated_at = CURRENT_TIMESTAMP
      WHERE bible_version_id IN (
        SELECT id
        FROM bible_versions
        WHERE UPPER(TRIM(abbreviation)) = 'KJV'
      )
      AND LOWER(SUBSTR(title, 1, 4)) = 'kjv '
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Original KJV title casing cannot be reconstructed"
  end
end
