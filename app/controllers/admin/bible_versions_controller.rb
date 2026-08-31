module Admin
  class BibleVersionsController < BaseController
    before_action :set_bible_version, only: %i[show edit update destroy bulk_upload]

    def show
      @books = @bible_version.library_texts.with_attached_source_file
    end

    def new
      @bible_version = BibleVersion.new(status: "in_progress")
    end

    def create
      @bible_version = BibleVersion.new(bible_version_params)
      @bible_version.uploaded_by = current_user
      if @bible_version.save
        redirect_to admin_bible_version_path(@bible_version), notice: "#{@bible_version.name} was added. You can upload its books now."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @bible_version.update(bible_version_params)
        redirect_to admin_bible_version_path(@bible_version), notice: "Bible version updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def bulk_upload
      result = BibleVersionBulkImporter.new(
        bible_version: @bible_version,
        uploaded_by: current_user,
        folder_files: params[:folder_books],
        archive: params[:archive]
      ).call

      flash[:notice] = "#{result.imported_count} #{"book".pluralize(result.imported_count)} uploaded to #{@bible_version.name}."
      flash[:alert] = "Skipped: #{result.errors.join("; ")}" if result.errors.any?
      redirect_to admin_bible_version_path(@bible_version)
    rescue BibleVersionBulkImporter::ImportError => error
      redirect_to admin_bible_version_path(@bible_version), alert: error.message
    end

    def destroy
      name = @bible_version.name
      if BibleBook.joins(:library_text).where(library_texts: { bible_version_id: @bible_version.id }).exists?
        redirect_to admin_bible_version_path(@bible_version), alert: "#{name} is used in a reader’s Bible and cannot be deleted. Mark its books In the works to remove them from the picker.", status: :see_other
        return
      end
      @bible_version.destroy!
      redirect_to admin_root_path, notice: "#{name} and its uploaded books were removed.", status: :see_other
    end

    private

    def set_bible_version
      @bible_version = BibleVersion.find(params[:id])
    end

    def bible_version_params
      params.require(:bible_version).permit(:name, :abbreviation, :status, :notes, :position)
    end
  end
end
