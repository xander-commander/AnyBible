class BibleVersion < ApplicationRecord
  STATUSES = LibraryText::STATUSES

  belongs_to :uploaded_by, class_name: "User", optional: true
  has_many :library_texts, -> { ordered_within_version }, dependent: :destroy, inverse_of: :bible_version

  validates :name, presence: true, length: { maximum: 120 }, uniqueness: { case_sensitive: false }
  validates :abbreviation, length: { maximum: 24 }
  validates :status, inclusion: { in: STATUSES.values }
  validates :notes, length: { maximum: 2_000 }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :ordered, -> { order(:position, :name) }

  def status_name
    STATUSES.key(status)
  end
end
