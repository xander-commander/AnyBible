class AlignBibleBookStatusesWithVersions < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE library_texts
      SET status = bible_versions.status
      FROM bible_versions
      WHERE library_texts.bible_version_id = bible_versions.id
    SQL
  end

  def down
  end
end
