require "stringio"
require "zip"

class BibleVersionBulkImporter
  MAX_FILES = 200
  MAX_ARCHIVE_BYTES = 500.megabytes
  MAX_PDF_BYTES = 100.megabytes
  MAX_EXPANDED_BYTES = 1.gigabyte

  Result = Data.define(:imported_count, :errors)
  ImportError = Class.new(StandardError)

  def initialize(bible_version:, uploaded_by:, folder_files: nil, archive: nil)
    @bible_version = bible_version
    @uploaded_by = uploaded_by
    @folder_files = Array(folder_files).compact_blank
    @archive = archive
    @imported_count = 0
    @errors = []
    @next_position = @bible_version.library_texts.maximum(:position).to_i + 1
  end

  def call
    raise ImportError, "Choose a folder of PDFs or a ZIP file." if @folder_files.empty? && @archive.blank?
    raise ImportError, "A bulk upload can contain at most #{MAX_FILES} PDF files." if @folder_files.size > MAX_FILES

    @folder_files.each { |upload| import_uploaded_pdf(upload) }
    import_archive if @archive.present?

    raise ImportError, "No PDF files were found in that upload." if @imported_count.zero? && @errors.empty?

    Result.new(imported_count: @imported_count, errors: @errors)
  rescue Zip::Error => error
    raise ImportError, "The ZIP file could not be read: #{error.message}"
  end

  private

  def import_archive
    unless zip_filename?(@archive.original_filename)
      raise ImportError, "The archive must be a .zip file."
    end
    if @archive.size > MAX_ARCHIVE_BYTES
      raise ImportError, "The ZIP file must be smaller than #{MAX_ARCHIVE_BYTES / 1.megabyte} MB."
    end

    Zip::File.open(@archive.tempfile.path) do |zip|
      entries = zip.entries.reject(&:directory?).select { |entry| pdf_filename?(entry.name) }
      if @folder_files.size + entries.size > MAX_FILES
        raise ImportError, "A bulk upload can contain at most #{MAX_FILES} PDF files."
      end
      if entries.sum(&:size) > MAX_EXPANDED_BYTES
        raise ImportError, "The PDFs inside the ZIP expand beyond the #{MAX_EXPANDED_BYTES / 1.megabyte} MB limit."
      end

      entries.sort_by(&:name).each do |entry|
        if entry.size > MAX_PDF_BYTES
          @errors << "#{safe_filename(entry.name)} is larger than 100 MB"
          next
        end

        data = entry.get_input_stream.read(MAX_PDF_BYTES + 1)
        import_pdf(io: StringIO.new(data), filename: safe_filename(entry.name), byte_size: data.bytesize)
      end
    end
  end

  def import_uploaded_pdf(upload)
    filename = safe_filename(upload.original_filename)
    unless pdf_filename?(filename)
      @errors << "#{filename} is not a PDF"
      return
    end

    import_pdf(io: upload.tempfile, filename: filename, byte_size: upload.size)
  end

  def import_pdf(io:, filename:, byte_size:)
    if byte_size > MAX_PDF_BYTES
      @errors << "#{filename} is larger than 100 MB"
      return
    end
    unless pdf_signature?(io)
      @errors << "#{filename} is not a valid PDF"
      return
    end

    title, position = book_identity(filename)
    if @bible_version.library_texts.where("LOWER(title) = ?", title.downcase).exists?
      @errors << "#{title} already exists"
      return
    end

    book = @bible_version.library_texts.new(
      title: title,
      version: @bible_version.name,
      collection: "bible_versions",
      status: @bible_version.status,
      position: position,
      uploaded_by: @uploaded_by
    )
    io.rewind
    book.source_file.attach(io: io, filename: filename, content_type: "application/pdf")
    book.save!
    prepare_epub_text(book)
    @imported_count += 1
  rescue ActiveRecord::RecordInvalid => error
    @errors << "#{filename}: #{error.record.errors.full_messages.to_sentence}"
  rescue PdfTextExtractor::ExtractionError => error
    Rails.logger.warn("EPUB text extraction failed during bulk import for #{filename}: #{error.message}")
    @imported_count += 1
  end

  def prepare_epub_text(book)
    text = PdfTextExtractor.call(book.source_file)
    book.update_column(:formatted_text, text.presence)
  end

  def pdf_signature?(io)
    io.rewind
    valid = io.read(5) == "%PDF-"
    io.rewind
    valid
  end

  def book_identity(filename)
    stem = File.basename(filename, File.extname(filename))
    numbered = stem.match(/\A\s*(\d{1,3})[\s._-]+(.+)\z/)
    position = numbered ? numbered[1].to_i : next_position
    raw_title = numbered ? numbered[2] : stem
    title = titleize_with_version_abbreviation(raw_title)
    [ title, position ]
  end

  def titleize_with_version_abbreviation(raw_title)
    title = raw_title.tr("_-", " ").squish.titleize
    abbreviation = @bible_version.abbreviation.to_s.squish
    return title if abbreviation.blank?

    titleized_abbreviation = abbreviation.tr("_-", " ").squish.titleize
    prefix = /\A#{Regexp.escape(titleized_abbreviation)}(?=\s|\z)/i
    title.sub(prefix, abbreviation)
  end

  def next_position
    position = @next_position
    @next_position += 1
    position
  end

  def safe_filename(filename)
    File.basename(filename.to_s.tr("\\", "/"))
  end

  def pdf_filename?(filename)
    File.extname(filename.to_s).casecmp?(".pdf")
  end

  def zip_filename?(filename)
    File.extname(filename.to_s).casecmp?(".zip")
  end
end
