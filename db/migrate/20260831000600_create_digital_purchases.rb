class CreateDigitalPurchases < ActiveRecord::Migration[8.1]
  def change
    create_table :digital_purchases do |t|
      t.references :user, null: false, foreign_key: true
      t.references :bible, null: false, foreign_key: true
      t.string :file_type, null: false
      t.string :status, null: false, default: "pending"
      t.integer :price_cents, null: false
      t.string :currency, null: false, default: "USD"
      t.string :stripe_checkout_session_id
      t.string :stripe_payment_intent_id
      t.integer :stripe_tax_cents
      t.integer :charged_total_cents
      t.datetime :paid_at

      t.timestamps
    end

    add_index :digital_purchases, %i[user_id bible_id file_type], unique: true
    add_index :digital_purchases, :stripe_checkout_session_id, unique: true
  end
end
