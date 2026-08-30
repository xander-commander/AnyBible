module Admin
  class LibraryTextsController < BaseController
    before_action :set_library_text, only: %i[show edit update destroy]

    def index
      @bible_versions = BibleVersion.includes(library_texts: { source_file_attachment: :blob }).ordered
      @library_texts = LibraryText.where.not(collection: "bible_versions").with_attached_source_file.ordered.group_by(&:collection)
    end

    def show
    end

    def new
      @bible_version = BibleVersion.find(params[:bible_version_id]) if params[:bible_version_id]
      @library_text = if @bible_version
        @bible_version.library_texts.new(collection: "bible_versions", status: "in_progress")
      else
        LibraryText.new(collection: params[:collection].presence_in(non_bible_collections) || "expanded_canon", status: "in_progress")
      end
    end

    def create
      @bible_version = BibleVersion.find(params[:bible_version_id]) if params[:bible_version_id]
      @library_text = @bible_version ? @bible_version.library_texts.new(library_text_params) : LibraryText.new(library_text_params)
      @library_text.collection = "bible_versions" if @bible_version
      @library_text.version = @bible_version.name if @bible_version
      @library_text.uploaded_by = current_user
      if @library_text.save
        epub_ready = prepare_epub_text(@library_text)
        destination = @bible_version ? admin_bible_version_path(@bible_version) : admin_library_text_path(@library_text)
        notice = epub_ready ? "#{@library_text.title} was added and prepared for EPUB." : "#{@library_text.title} was added. Its PDF may need OCR before EPUB export."
        redirect_to destination, notice: notice
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      @bible_version = @library_text.bible_version
    end

    def update
      @bible_version = @library_text.bible_version
      @library_text.version = @bible_version.name if @bible_version
      if @library_text.update(library_text_params)
        epub_ready = source_file_submitted? ? prepare_epub_text(@library_text) : @library_text.formatted_text.present?
        notice = epub_ready ? "Library text updated and ready for EPUB." : "Library text updated. Its PDF may need OCR before EPUB export."
        redirect_to admin_library_text_path(@library_text), notice: notice
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      title = @library_text.title
      bible_version = @library_text.bible_version
      if @library_text.bible_books.exists?
        redirect_to admin_library_text_path(@library_text), alert: "#{title} is used in a reader’s Bible and cannot be deleted. Mark it In the works to remove it from the picker."
        return
      end
      @library_text.destroy!
      redirect_to(bible_version ? admin_bible_version_path(bible_version) : admin_root_path, notice: "#{title} was removed from the library.")
    end

    private

    def set_library_text
      @library_text = LibraryText.with_attached_source_file.find(params[:id])
    end

    def library_text_params
      params.require(:library_text).permit(:title, :version, :collection, :status, :notes, :position, :source_file)
    end

    def non_bible_collections
      LibraryText::COLLECTIONS.values - [ "bible_versions" ]
    end

    def source_file_submitted?
      params.dig(:library_text, :source_file).present?
    end

    def prepare_epub_text(library_text)
      return false unless library_text.source_file.attached?

      text = PdfTextExtractor.call(library_text.source_file)
      library_text.update_column(:formatted_text, text.presence)
      text.present?
    rescue PdfTextExtractor::ExtractionError => error
      Rails.logger.warn("EPUB text extraction failed for LibraryText #{library_text.id}: #{error.message}")
      library_text.update_column(:formatted_text, nil)
      false
    end
  end
end
