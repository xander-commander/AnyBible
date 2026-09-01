class PrintProof < ApplicationRecord
  SOFTCOVER_PACKAGE_ID = "0600X0900.BW.STD.PB.060UC444.MXX".freeze
  PRODUCTS = {
    SOFTCOVER_PACKAGE_ID => "6 × 9 softcover · standard B&W · 60# cream · matte"
  }.freeze
  STATUSES = %w[draft approved quoted ordering ordered].freeze

  belongs_to :bible
  has_one_attached :interior
  has_one_attached :cover

  validates :page_count, numericality: { only_integer: true, greater_than_or_equal_to: 24, less_than_or_equal_to: 800 }
  validates :pod_package_id, inclusion: { in: PRODUCTS.keys }
  validates :status, inclusion: { in: STATUSES }
  validate :print_files_are_pdfs

  def approved? = approved_at.present?
  def quoted? = status == "quoted"
  def ordered? = status == "ordered"
  def product_name = PRODUCTS.fetch(pod_package_id)

  private

  def print_files_are_pdfs
    { interior: interior, cover: cover }.each do |name, attachment|
      next unless attachment.attached?
      errors.add(name, "must be a PDF") unless attachment.content_type == "application/pdf" && attachment.filename.to_s.downcase.end_with?(".pdf")
      errors.add(name, "must be smaller than 100 MB") if attachment.byte_size > 100.megabytes
    end
  end
end
