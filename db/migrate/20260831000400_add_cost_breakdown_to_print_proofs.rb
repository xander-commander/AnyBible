class AddCostBreakdownToPrintProofs < ActiveRecord::Migration[8.1]
  def change
    change_table :print_proofs, bulk: true do |t|
      t.integer :lulu_print_cost_cents
      t.integer :shipping_and_fees_cents
      t.integer :marked_up_print_price_cents
    end

    reversible do |direction|
      direction.up do
        execute <<~SQL.squish
          UPDATE print_proofs
          SET status = 'approved', quoted_cost = '{}', shipping_address = '{}',
              lulu_cost_cents = NULL, retail_price_cents = NULL, currency = NULL,
              markup_percent = NULL, stripe_checkout_session_id = NULL
          WHERE paid_at IS NULL AND status IN ('quoted', 'payment_pending')
        SQL
      end
    end
  end
end
