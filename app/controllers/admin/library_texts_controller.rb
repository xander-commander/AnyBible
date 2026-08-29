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
        destination = @bible_version ? admin_bible_version_path(@bible_version) : admin_library_text_path(@library_text)
        redirect_to destination, notice: "#{@library_text.title} was added to the library."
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
        redirect_to admin_library_text_path(@library_text), notice: "Library text updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      title = @library_text.title
      bible_version = @library_text.bible_version
      @library_text.destroy!
      redirect_to(bible_version ? admin_bible_version_path(bible_version) : admin_root_path, notice: "#{title} was removed from the library.")
    end

    private

    def set_library_text
      @library_text = LibraryText.with_attached_source_file.find(params[:id])
    end

    def library_text_params
      params.require(:library_text).permit(:title, :version, :collection, :status, :notes, :formatted_text, :position, :source_file)
    end

    def non_bible_collections
      LibraryText::COLLECTIONS.values - [ "bible_versions" ]
    end
  end
end
