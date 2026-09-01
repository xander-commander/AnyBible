class HomeController < ApplicationController
  def index
    @featured_bibles = Bible.published.includes(:user, :bible_books).recent.limit(3)
    @available_library_titles = LibraryText.available_for_bibles.includes(:bible_version).map { |text| text.display_title.downcase }.uniq
  end
end
