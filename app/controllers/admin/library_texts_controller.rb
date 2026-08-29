module Admin
  class LibraryTextsController < BaseController
    before_action :set_library_text, only: %i[show edit update destroy]

    def index
      @library_texts = LibraryText.with_attached_source_file.ordered.group_by(&:collection)
    end

    def show
    end

    def new
      @library_text = LibraryText.new(
        collection: params[:collection].presence_in(LibraryText::COLLECTIONS.values) || "bible_versions",
        status: "in_progress"
      )
    end

    def create
      @library_text = LibraryText.new(library_text_params)
      @library_text.uploaded_by = current_user
      if @library_text.save
        redirect_to admin_library_text_path(@library_text), notice: "#{@library_text.title} was added to the library."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @library_text.update(library_text_params)
        redirect_to admin_library_text_path(@library_text), notice: "Library text updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      title = @library_text.title
      @library_text.destroy!
      redirect_to admin_root_path, notice: "#{title} was removed from the library."
    end

    private

    def set_library_text
      @library_text = LibraryText.with_attached_source_file.find(params[:id])
    end

    def library_text_params
      params.require(:library_text).permit(:title, :version, :collection, :status, :notes, :formatted_text, :position, :source_file)
    end
  end
end
