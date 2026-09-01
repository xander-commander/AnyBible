class ResetUnpaidPrintQuotesForFlatShipping < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE print_proofs
      SET status = 'approved', quoted_cost = '{}',
          lulu_cost_cents = NULL, lulu_print_cost_cents = NULL,
          shipping_and_fees_cents = NULL, marked_up_print_price_cents = NULL,
          retail_price_cents = NULL, currency = NULL, markup_percent = NULL,
          updated_at = CURRENT_TIMESTAMP
      WHERE paid_at IS NULL AND stripe_checkout_session_id IS NULL AND status = 'quoted'
    SQL
  end

  def down
  end
end
