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
    "Young’s Literal Translation (YLT)",
    "Darby Bible",
    "Tyndale Bible",
    "Coverdale Bible",
    "Matthew Bible",
    "Taverner’s Bible",
    "Great Bible",
    "Geneva Bible",
    "Bishops’ Bible",
    "JPS 1917"
  ].freeze

  belongs_to :bible, inverse_of: :bible_books
  belongs_to :library_text, optional: true
  has_one_attached :source_file

  before_validation :sync_library_metadata

  validates :title, presence: true, length: { maximum: 100 }
  validates :version, inclusion: { in: AVAILABLE_VERSIONS, allow_blank: true }, unless: -> { library_text.present? }
  validates :library_text_id, uniqueness: { scope: :bible_id }, allow_nil: true
  validates :content, length: { maximum: 2_000_000 }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :source_file_is_pdf
  validate :library_text_is_available, if: -> { library_text_id.present? && will_save_change_to_library_text_id? }

  def readable_content
    library_text&.formatted_text.presence || content
  end

  def source_document
    return library_text.source_file if library_text&.source_file&.attached?

    source_file
  end

  private

  def sync_library_metadata
    return unless library_text

    self.title = library_text.title
    self.version = library_text.bible_version&.name || library_text.version
  end

  def library_text_is_available
    return unless library_text
    return if library_text.status == "available"

    errors.add(:library_text, "is not available in the library")
  end

  def source_file_is_pdf
    return unless source_file.attached?

    errors.add(:source_file, "must be smaller than 100 MB") if source_file.byte_size > 100.megabytes
    return if source_file.content_type == "application/pdf" && source_file.filename.to_s.downcase.end_with?(".pdf")

    errors.add(:source_file, "must be a supported book file")
  end
end
