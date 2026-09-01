class AddPaymentsToPrintProofs < ActiveRecord::Migration[8.1]
  def change
    change_table :print_proofs, bulk: true do |t|
      t.integer :lulu_cost_cents
      t.integer :retail_price_cents
      t.string :currency
      t.decimal :markup_percent, precision: 7, scale: 3
      t.string :stripe_checkout_session_id
      t.string :stripe_payment_intent_id
      t.datetime :paid_at
      t.text :fulfillment_error
    end

    add_index :print_proofs, :stripe_checkout_session_id, unique: true
  end
end
