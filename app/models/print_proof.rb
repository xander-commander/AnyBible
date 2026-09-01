class PrintProof < ApplicationRecord
  SOFTCOVER_PACKAGE_ID = "0600X0900.BW.STD.PB.060UC444.MXX".freeze
  CASEWRAP_PACKAGE_ID = "0600X0900.BW.STD.CW.060UC444.MXX".freeze
  COVER_COLORS = %w[navy black gray red tan green].freeze
  DEFAULT_COVER_COLOR = "navy".freeze
  COVER_FINISHES = {
    "matte" => { label: "Matte", note: "subdued, natural, and scratch resistant", code: "M" },
    "glossy" => { label: "Glossy", note: "shiny, durable, and color enhancing", code: "G" }
  }.freeze
  DEFAULT_COVER_FINISH = "matte".freeze
  PAPERS = {
    "cream" => { label: "60# Cream", note: "uncoated · warm, traditional", code: "060UC444" },
    "white" => { label: "60# White", note: "uncoated · bright, neutral", code: "060UW444" }
  }.freeze
  DEFAULT_PAPER_TYPE = "cream".freeze
  LINEN_CODES = {
    "navy" => "N", "black" => "B", "gray" => "G",
    "red" => "R", "tan" => "T", "green" => "F"
  }.freeze
  FOIL_COLORS = {
    "gold" => { label: "Gold", code: "G" },
    "black" => { label: "Black", code: "B" },
    "white" => { label: "White", code: "W" }
  }.freeze
  DEFAULT_FOIL_COLOR = "gold".freeze
  FOIL_STAMP_MAX_LENGTH = 42
  FOIL_UNSUPPORTED_CHARACTERS = /[^A-Z0-9 \[\];',.\/!`^&*()~+=:?"°-]/
  BINDINGS = {
    "paperback" => { label: "Paperback", minimum_pages: 32, note: "perfect-bound softcover" },
    "casewrap" => { label: "Hardcover Casewrap", minimum_pages: 24, note: "printed hard cover" },
    "linen_wrap" => { label: "Hardcover Linen Wrap", minimum_pages: 24, note: "linen + dust jacket" }
  }.freeze
  STATUSES = %w[draft approved quoted payment_pending paid ordering ordered fulfillment_failed].freeze

  belongs_to :bible
  has_one_attached :interior
  has_one_attached :cover

  before_validation :normalize_foil_stamp_text
  before_validation :assign_pod_package_id

  validates :page_count, numericality: { only_integer: true, greater_than_or_equal_to: 24, less_than_or_equal_to: 800 }
  validates :binding_type, inclusion: { in: BINDINGS.keys }
  validates :cover_color, inclusion: { in: COVER_COLORS }
  validates :cover_finish, inclusion: { in: COVER_FINISHES.keys }
  validates :paper_type, inclusion: { in: PAPERS.keys }
  validates :foil_color, inclusion: { in: FOIL_COLORS.keys }
  validates :foil_stamp_title, :foil_stamp_author, length: { maximum: FOIL_STAMP_MAX_LENGTH }
  validates :pod_package_id, presence: true
  validate :page_count_meets_binding_minimum
  validate :cover_finish_supported_by_binding
  validate :foil_stamp_total_length
  validates :status, inclusion: { in: STATUSES }
  validates :lulu_cost_cents, :lulu_print_cost_cents, :marked_up_print_price_cents, :retail_price_cents, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :shipping_and_fees_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :stripe_tax_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :charged_total_cents, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :currency, inclusion: { in: %w[USD] }, allow_nil: true
  validates :markup_percent, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 500 }, allow_nil: true
  validate :print_files_are_pdfs

  def approved? = approved_at.present?
  def quoted? = %w[quoted payment_pending].include?(status)
  def paid? = paid_at.present?
  def ordered? = status == "ordered"
  def self.package_id_for(binding_type, cover_color = DEFAULT_COVER_COLOR, paper_type = DEFAULT_PAPER_TYPE, cover_finish = DEFAULT_COVER_FINISH, foil_color = DEFAULT_FOIL_COLOR)
    paper_code = PAPERS.fetch(paper_type.to_s).fetch(:code)
    finish_code = COVER_FINISHES.fetch(cover_finish.to_s).fetch(:code)
    case binding_type.to_s
    when "paperback" then "0600X0900.BW.STD.PB.#{paper_code}.#{finish_code}XX"
    when "casewrap" then "0600X0900.BW.STD.CW.#{paper_code}.#{finish_code}XX"
    when "linen_wrap"
      raise ArgumentError, "Linen Wrap does not support a separate glossy finish" unless cover_finish.to_s == DEFAULT_COVER_FINISH
      linen_code = LINEN_CODES.fetch(cover_color.to_s) { raise ArgumentError, "Unsupported linen color" }
      foil_code = FOIL_COLORS.fetch(foil_color.to_s) { raise ArgumentError, "Unsupported foil color" }.fetch(:code)
      suffix = "M#{linen_code}#{foil_code}"
      "0600X0900.BW.STD.LW.#{paper_code}.#{suffix}"
    else
      raise ArgumentError, "Unsupported binding"
    end
  end

  def self.minimum_pages_for(binding_type)
    BINDINGS.fetch(binding_type.to_s).fetch(:minimum_pages)
  end

  def self.normalize_foil_text(value)
    value.to_s.unicode_normalize(:nfkd)
      .gsub(/\p{Mn}/, "")
      .upcase
      .tr("—–", "--")
      .gsub(FOIL_UNSUPPORTED_CHARACTERS, "")
      .squish
  end

  def product_name
    cover_option = if linen_wrap?
      "#{cover_color.titleize} linen · #{FOIL_COLORS.fetch(foil_color).fetch(:label)} foil"
    else
      "#{COVER_FINISHES.fetch(cover_finish).fetch(:label)} finish"
    end
    "6 × 9 #{BINDINGS.fetch(binding_type).fetch(:label)} · standard B&W · #{PAPERS.fetch(paper_type).fetch(:label)} · #{cover_option}"
  end
  def minimum_pages = self.class.minimum_pages_for(binding_type)
  def linen_wrap? = binding_type == "linen_wrap"
  def foil_stamp_allowed? = linen_wrap? && page_count.to_i > 80

  def retail_price
    retail_price_cents.to_i / 100.0
  end

  def marked_up_print_price
    marked_up_print_price_cents.to_i / 100.0
  end

  def shipping_and_fees
    shipping_and_fees_cents.to_i / 100.0
  end

  private

  def normalize_foil_stamp_text
    self.foil_stamp_title = self.class.normalize_foil_text(foil_stamp_title)
    self.foil_stamp_author = self.class.normalize_foil_text(foil_stamp_author)
  end

  def assign_pod_package_id
    self.pod_package_id = self.class.package_id_for(binding_type, cover_color, paper_type, cover_finish, foil_color)
  rescue ArgumentError, KeyError
    self.pod_package_id = nil
  end

  def page_count_meets_binding_minimum
    return if page_count.blank? || !BINDINGS.key?(binding_type)
    errors.add(:page_count, "must be at least #{minimum_pages} for #{BINDINGS.fetch(binding_type).fetch(:label)}") if page_count < minimum_pages
  end

  def cover_finish_supported_by_binding
    return unless binding_type == "linen_wrap" && cover_finish != DEFAULT_COVER_FINISH
    errors.add(:cover_finish, "must be Matte for Hardcover Linen Wrap")
  end

  def foil_stamp_total_length
    return unless linen_wrap?
    return if foil_stamp_title.to_s.length + foil_stamp_author.to_s.length <= FOIL_STAMP_MAX_LENGTH

    errors.add(:foil_stamp_title, "and author must use #{FOIL_STAMP_MAX_LENGTH} characters or fewer in total")
  end

  def print_files_are_pdfs
    { interior: interior, cover: cover }.each do |name, attachment|
      next unless attachment.attached?
      errors.add(name, "must be a PDF") unless attachment.content_type == "application/pdf" && attachment.filename.to_s.downcase.end_with?(".pdf")
      errors.add(name, "must be smaller than 100 MB") if attachment.byte_size > 100.megabytes
    end
  end
end
