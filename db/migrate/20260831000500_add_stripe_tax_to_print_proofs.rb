class AddStripeTaxToPrintProofs < ActiveRecord::Migration[8.1]
  def change
    change_table :print_proofs, bulk: true do |t|
      t.string :stripe_customer_id
      t.integer :stripe_tax_cents
      t.integer :charged_total_cents
    end
  end
end
