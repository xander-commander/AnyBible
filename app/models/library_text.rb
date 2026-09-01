class LibraryText < ApplicationRecord
  COLLECTIONS = {
    "Bible versions" => "bible_versions",
    "Additional ancient collections" => "expanded_canon",
    "Early church library" => "early_church",
    "Apocalypses" => "apocalypses",
    "Testaments" => "testaments",
    "Fragments & other writings" => "fragments"
  }.freeze

  STATUSES = {
    "In the works" => "in_progress",
    "Ready" => "available"
  }.freeze

  belongs_to :uploaded_by, class_name: "User", optional: true
  belongs_to :bible_version, optional: true, inverse_of: :library_texts
  has_many :bible_books, dependent: :restrict_with_error
  has_one_attached :source_file

  before_validation :normalize_bible_version_abbreviation_in_title

  validates :title, presence: true, length: { maximum: 160 }
  validates :version, length: { maximum: 120 }
  validates :collection, inclusion: { in: COLLECTIONS.values }
  validates :status, inclusion: { in: STATUSES.values }
  validates :notes, length: { maximum: 2_000 }
  validates :formatted_text, length: { maximum: 5_000_000 }
  validate :source_file_is_pdf
  validate :bible_version_required_for_bible_book

  scope :ordered, -> { order(:collection, :position, :title) }
  scope :ordered_within_version, -> { order(:position, :title) }
  scope :available_for_bibles, lambda {
    left_outer_joins(:bible_version).where(
      "library_texts.status = :available OR bible_versions.status = :available",
      available: "available"
    )
  }

  def collection_name
    COLLECTIONS.key(collection)
  end

  def status_name
    STATUSES.key(status)
  end

  def display_title
    abbreviation = bible_version&.abbreviation.to_s.squish
    return title if abbreviation.blank?

    title.sub(/\A#{Regexp.escape(abbreviation)}(?=\s|\z)\s*/i, "").presence || title
  end

  def bible_book?
    collection == "bible_versions"
  end

  def available_for_bible?
    status == "available" || bible_version&.status == "available"
  end

  private

  def normalize_bible_version_abbreviation_in_title
    abbreviation = bible_version&.abbreviation.to_s.squish
    return if title.blank? || abbreviation.blank?

    titleized_abbreviation = abbreviation.tr("_-", " ").squish.titleize
    prefix = /\A#{Regexp.escape(titleized_abbreviation)}(?=\s|\z)/i
    self.title = title.sub(prefix, abbreviation)
  end

  def bible_version_required_for_bible_book
    errors.add(:bible_version, "must be selected") if bible_book? && bible_version.blank?
  end

  def source_file_is_pdf
    return unless source_file.attached?

    errors.add(:source_file, "must be smaller than 100 MB") if source_file.byte_size > 100.megabytes
    return if source_file.content_type == "application/pdf" && source_file.filename.to_s.downcase.end_with?(".pdf")

    errors.add(:source_file, "must be a PDF")
  end
end
