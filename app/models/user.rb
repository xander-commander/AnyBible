class User < ApplicationRecord
  TERMS_VERSION = "2026-08-31".freeze
  PRIVACY_VERSION = "2026-08-31".freeze

  attr_accessor :legal_agreement

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_many :bibles, dependent: :destroy
  has_many :digital_purchases, dependent: :destroy
  has_many :feedbacks, dependent: :destroy
  has_many :uploaded_library_texts, class_name: "LibraryText", foreign_key: :uploaded_by_id, dependent: :nullify
  has_many :uploaded_bible_versions, class_name: "BibleVersion", foreign_key: :uploaded_by_id, dependent: :nullify

  validates :legal_agreement, presence: { message: "must be accepted" }, on: :create
  validates :legal_agreement, acceptance: { accept: "1", message: "must be accepted" }, on: :create
  validates :full_name, length: { maximum: 100 }

  before_create :record_legal_acceptance
  before_create :make_first_user_an_admin

  def display_name
    full_name.presence || email.split("@").first.tr("._-", " ").titleize
  end

  private

  def record_legal_acceptance
    accepted_at = Time.current
    self.terms_accepted_at = accepted_at
    self.privacy_accepted_at = accepted_at
    self.terms_version = TERMS_VERSION
    self.privacy_version = PRIVACY_VERSION
  end

  def make_first_user_an_admin
    self.admin = true unless User.exists?
  end
end
