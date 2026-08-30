require "open3"

class PdfTextExtractor
  class ExtractionError < StandardError; end

  def self.call(attachment, reader_class: PDF::Reader)
    attachment.open do |file|
      text = extract_with_poppler(file.path)
      text = reader_class.new(file.path).pages.map(&:text).join("\n\n") if text.blank?
      return normalize(text)
    end
  rescue PDF::Reader::MalformedPDFError, PDF::Reader::EncryptedPDFError, ArgumentError => error
    raise ExtractionError, error.message
  end

  def self.extract_with_poppler(path)
    output, _error, status = Open3.capture3("pdftotext", "-layout", "-nopgbrk", path.to_s, "-")
    status.success? ? output : ""
  rescue Errno::ENOENT
    ""
  end

  def self.normalize(text)
    first_heading = text.lines.map(&:strip).find(&:present?)
    seen_heading = false
    paragraphs = []
    current = []

    text.lines.each do |raw_line|
      line = raw_line.strip
      next if line.match?(/\A\d+\z/)
      if line == first_heading
        next if seen_heading
        seen_heading = true
      end

      if line.blank? || line.match?(/\ACHAPTER\s+\d+\z/i)
        paragraphs << current.join(" ") if current.any?
        current = []
        paragraphs << line if line.present?
      else
        current << line
      end
    end
    paragraphs << current.join(" ") if current.any?
    paragraphs.reject(&:blank?).join("\n\n").strip
  end

  private_class_method :extract_with_poppler, :normalize
end
