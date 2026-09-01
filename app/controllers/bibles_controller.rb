class BiblesController < ApplicationController
  before_action :authenticate_user!, except: %i[show read explore]
  before_action :set_bible, only: %i[show read edit update destroy fork]
  before_action :ensure_visible!, only: %i[show read fork]
  before_action :ensure_owner!, only: %i[edit update destroy]

  def index
    @bibles = current_user.bibles.includes(:bible_books, :forked_from).recent
  end

  def explore
    @bibles = Bible.published.includes(:user, :bible_books, :forked_from).recent
  end

  def show
    load_books
    @print_proof = @bible.print_proof if user_signed_in? && @bible.user == current_user
    @digital_purchases = if user_signed_in?
      current_user.digital_purchases.where(bible: @bible, status: "paid").index_by(&:file_type)
    else
      {}
    end
  end

  def read
    load_books
  end

  def new
    @bible = current_user.bibles.new(public: true)
    load_library
  end

  def create
    @bible = current_user.bibles.new(bible_params)
    normalize_positions
    require_a_book
    if @bible.errors.empty? && @bible.save
      notice = @bible.public? ? "Your edition is ready to read, share, export, or print." : "Your private edition is ready to read, export, or print."
      redirect_to bible_path(@bible), notice: notice
    else
      load_library
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    load_library
  end

  def update
    @bible.assign_attributes(bible_params)
    normalize_positions
    require_a_book
    if @bible.errors.empty? && @bible.save
      redirect_to edit_bible_path(@bible), notice: "Changes saved. This Bible is now #{@bible.public? ? "public" : "private"}."
    else
      load_library
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @bible.destroy!
    redirect_to library_path, notice: "Bible deleted."
  end

  def fork
    copy = @bible.fork_for(current_user)
    redirect_to bible_path(copy), notice: "Fork created. You can read, share, export, or edit it now."
  end

  private

  def set_bible
    @bible = Bible.find_by!(slug: params[:slug])
  end

  def ensure_owner!
    raise ActiveRecord::RecordNotFound unless @bible.user == current_user
  end

  def ensure_visible!
    return if @bible.public? || (user_signed_in? && @bible.user == current_user)

    raise ActiveRecord::RecordNotFound
  end

  def bible_params
    params.require(:bible).permit(
      :title, :description, :public,
      bible_books_attributes: %i[id library_text_id position _destroy]
    )
  end

  def normalize_positions
    @bible.bible_books.reject(&:marked_for_destruction?).sort_by { |book| book.position.to_i }.each_with_index { |book, index| book.position = index }
  end

  def require_a_book
    return if @bible.bible_books.reject(&:marked_for_destruction?).any?

    @bible.errors.add(:bible_books, "must include at least one book")
  end

  def load_library
    @available_library_texts = LibraryText.available_for_bibles
      .includes(:bible_version, source_file_attachment: :blob)
      .ordered
  end

  def load_books
    @books = @bible.bible_books.includes(library_text: { source_file_attachment: :blob }).with_attached_source_file
  end
end
