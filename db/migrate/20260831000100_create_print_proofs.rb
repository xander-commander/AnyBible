class CreatePrintProofs < ActiveRecord::Migration[8.1]
  def change
    create_table :print_proofs do |t|
      t.references :bible, null: false, foreign_key: true, index: { unique: true }
      t.integer :page_count, null: false
      t.string :pod_package_id, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :approved_at
      t.jsonb :shipping_address, null: false, default: {}
      t.jsonb :quoted_cost, null: false, default: {}
      t.bigint :lulu_print_job_id
      t.timestamps
    end
  end
end
