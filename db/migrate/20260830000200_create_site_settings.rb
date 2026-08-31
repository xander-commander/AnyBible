class CreateSiteSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :site_settings do |t|
      t.boolean :human_verification_required, null: false, default: false

      t.timestamps
    end
  end
end
