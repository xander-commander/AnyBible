class Bible < ApplicationRecord
  belongs_to :user
  belongs_to :forked_from, class_name: "Bible", optional: true
  has_many :forks, class_name: "Bible", foreign_key: :forked_from_id, dependent: :nullify
  has_many :bible_books, -> { order(:position, :created_at) }, dependent: :destroy, inverse_of: :bible

  accepts_nested_attributes_for :bible_books, allow_destroy: true, reject_if: :all_blank

  validates :title, presence: true, length: { maximum: 100 }
  validates :slug, presence: true, uniqueness: true
  validates :description, length: { maximum: 500 }

  before_validation :ensure_slug

  scope :published, -> { where(public: true) }
  scope :recent, -> { order(updated_at: :desc) }

  def to_param = slug

  def fork_for(new_owner)
    transaction do
      copy = new_owner.bibles.create!(
        title: "#{title} — remix",
        description: description,
        public: false,
        forked_from: self
      )

      bible_books.each do |book|
        copied_book = copy.bible_books.create!(
          title: book.title,
          version: book.version,
          content: book.content,
          position: book.position
        )
        if book.source_file.attached?
          copied_book.source_file.attach(
            io: StringIO.new(book.source_file.download),
            filename: book.source_file.filename,
            content_type: book.source_file.content_type
          )
        end
      end

      copy
    end
  end

  private

  def ensure_slug
    return if slug.present?

    base = title.to_s.parameterize.presence || "untitled-bible"
    candidate = base
    suffix = 2
    while self.class.where.not(id: id).exists?(slug: candidate)
      candidate = "#{base}-#{suffix}"
      suffix += 1
    end
    self.slug = candidate
  end
end
