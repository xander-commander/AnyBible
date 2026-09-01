class ResetUnpaidQuotesForStripeTax < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE print_proofs
      SET status = 'approved', quoted_cost = '{}', shipping_address = '{}',
          lulu_cost_cents = NULL, lulu_print_cost_cents = NULL,
          shipping_and_fees_cents = NULL, marked_up_print_price_cents = NULL,
          retail_price_cents = NULL, currency = NULL, markup_percent = NULL,
          stripe_checkout_session_id = NULL, stripe_customer_id = NULL
      WHERE paid_at IS NULL AND status IN ('quoted', 'payment_pending')
    SQL
  end

  def down
  end
end
