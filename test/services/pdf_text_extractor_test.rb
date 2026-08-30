require "test_helper"

class PdfTextExtractorTest < ActiveSupport::TestCase
  FakeFile = Data.define(:path)
  FakePage = Data.define(:text)
  FakeReader = Data.define(:pages)

  test "extracts readable pages without manual text entry" do
    attachment = Object.new
    attachment.define_singleton_method(:open) { |&block| block.call(FakeFile.new("/tmp/book.pdf")) }
    reader = FakeReader.new([ FakePage.new("Chapter 1\nIn the beginning."), FakePage.new("Chapter 2\nThus the heavens.") ])
    reader_class = Object.new
    reader_class.define_singleton_method(:new) { |_path| reader }

    assert_equal "Chapter 1\n\nIn the beginning.\n\nChapter 2\n\nThus the heavens.", PdfTextExtractor.call(attachment, reader_class: reader_class)
  end

  test "returns blank text when a PDF contains no readable text" do
    attachment = Object.new
    attachment.define_singleton_method(:open) { |&block| block.call(FakeFile.new("/tmp/scanned.pdf")) }
    reader = FakeReader.new([ FakePage.new("  ") ])
    reader_class = Object.new
    reader_class.define_singleton_method(:new) { |_path| reader }

    assert_equal "", PdfTextExtractor.call(attachment, reader_class: reader_class)
  end
end
