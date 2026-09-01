module ApplicationHelper
  SCRIPTURE_VERSE_PATTERN = /(?:\A|\s)(\d{1,3}(?:-\d{1,3})?)[ \t]+(?=[A-Z“‘'\(\[])/

  def bible_export_data(bible)
    bible.bible_books.map do |book|
      source_document = book.source_document
      library_text = book.library_text
      use_source_pdf = book.readable_content.blank? && source_document.attached?
      {
        title: library_text&.display_title || book.title,
        version: book.version,
        version_label: library_text&.bible_version&.abbreviation.presence || book.version,
        content: book.readable_content,
        pdf_url: use_source_pdf ? rails_blob_path(source_document, disposition: "attachment") : nil,
        filename: use_source_pdf ? source_document.filename.to_s : nil
      }
    end
  end

  def initials_for(user)
    user.display_name.split.first(2).map { |part| part.first }.join.upcase
  end

  def readable_scripture_html(content)
    source_blocks = content.to_s.strip.split(/\n\s*\n/).map(&:strip).reject(&:blank?)
    fragments = []
    chapter_blocks = []
    inside_chapter = false
    flush_chapter = lambda do
      next if chapter_blocks.empty?

      fragments.concat(Array(readable_scripture_block(chapter_blocks.join(" "))))
      chapter_blocks.clear
    end

    source_blocks.each_with_index do |text, index|
      chapter = text.match(/\ACHAPTER\s+(\d+)\z/i)
      if chapter
        flush_chapter.call
        fragments << content_tag(:h3, "Chapter #{chapter[1]}", class: "reading-chapter")
        inside_chapter = true
      elsif inside_chapter
        chapter_blocks << text
      elsif index.zero? && source_blocks[index + 1]&.match?(/\ACHAPTER\s+\d+\z/i)
        next
      else
        fragments.concat(Array(readable_scripture_block(text)))
      end
    end
    flush_chapter.call

    safe_join(fragments)
  end

  private

  def readable_scripture_block(text)
    matches = text.to_enum(:scan, SCRIPTURE_VERSE_PATTERN).map { Regexp.last_match }
    return content_tag(:p, text.gsub(/\s+/, " ").strip, class: "reading-prose") if matches.empty?

    fragments = []
    prefix = text[0...matches.first.begin(0)].to_s.strip
    fragments << content_tag(:p, prefix.gsub(/\s+/, " "), class: "reading-prose") if prefix.present?

    matches.each_with_index do |match, index|
      verse_start = match.end(0)
      verse_end = matches[index + 1]&.begin(0) || text.length
      verse_text = text[verse_start...verse_end].to_s.gsub(/\s+/, " ").strip
      fragments << content_tag(:p, class: "reading-verse") do
        safe_join([
          content_tag(:span, match[1], class: "reading-verse-number"),
          content_tag(:span, verse_text, class: "reading-verse-text")
        ])
      end
    end

    fragments
  end
end
