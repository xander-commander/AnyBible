class BibleBook < ApplicationRecord
  AVAILABLE_VERSIONS = [
    "King James Version"
  ].freeze

  COMING_SOON_VERSIONS = [
    "Brenton's Septuagint",
    "Douay–Rheims",
    "World English Bible (WEB)",
    "Berean Standard Bible (BSB)",
    "American Standard Version (ASV, 1901)",
    "Jewish Publication Society translation (JPS, 1917)",
    "Young’s Literal Translation (YLT)",
    "Darby Bible",
    "Tyndale Bible",
    "Coverdale Bible",
    "Matthew Bible",
    "Taverner’s Bible",
    "Great Bible",
    "Geneva Bible",
    "Bishops’ Bible"
  ].freeze

  belongs_to :bible, inverse_of: :bible_books
  has_one_attached :source_file

  validates :title, presence: true, length: { maximum: 100 }
  validates :version, inclusion: { in: AVAILABLE_VERSIONS, allow_blank: true }
  validates :content, length: { maximum: 2_000_000 }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :source_file_is_pdf

  private

  def source_file_is_pdf
    return unless source_file.attached?

    errors.add(:source_file, "must be smaller than 100 MB") if source_file.byte_size > 100.megabytes
    return if source_file.content_type == "application/pdf" && source_file.filename.to_s.downcase.end_with?(".pdf")

    errors.add(:source_file, "must be a supported book file")
  end
end
