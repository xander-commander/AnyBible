class DigitalPurchase < ApplicationRecord
  FILE_TYPES = %w[pdf epub].freeze
  PRICES = { "pdf" => 999, "epub" => 799 }.freeze
  STATUSES = %w[pending paid].freeze
  TAX_CODE = "txcd_10302000".freeze

  belongs_to :user
  belongs_to :bible

  validates :file_type, inclusion: { in: FILE_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validates :price_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :currency, inclusion: { in: %w[USD] }
  validates :file_type, uniqueness: { scope: %i[user_id bible_id] }

  def paid?
    status == "paid"
  end

  def display_price
    ApplicationController.helpers.number_to_currency(price_cents / 100.0)
  end
end
