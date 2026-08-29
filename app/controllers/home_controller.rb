class HomeController < ApplicationController
  def index
    @featured_bibles = Bible.published.includes(:user, :bible_books).recent.limit(3)
  end
end
