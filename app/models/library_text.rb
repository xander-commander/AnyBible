class LibraryText < ApplicationRecord
  COLLECTIONS = {
    "Bible versions" => "bible_versions",
    "Expanded canon & deuterocanon" => "expanded_canon",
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
  scope :available_for_bibles, -> { where(status: "available") }

  def collection_name
    COLLECTIONS.key(collection)
  end

  def status_name
    STATUSES.key(status)
  end

  def bible_book?
    collection == "bible_versions"
  end

  private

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
