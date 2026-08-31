module Admin
  class LuluController < BaseController
    def show
      @environment = Lulu::Client.environment
      @configured = Lulu::Client.configured?
      @bibles = Bible.includes(:user).recent.limit(100)
    end

    def check
      result = Lulu::Client.new.connection_check
      redirect_to admin_lulu_path, notice: "Lulu #{result.fetch("environment")} connected. #{result.fetch("count")} print jobs found."
    rescue Lulu::Client::Error => error
      redirect_to admin_lulu_path, alert: error.message
    end

    def demo
      bible = Bible.find_by(id: params[:bible_id])
      unless bible
        redirect_to admin_lulu_path, alert: "Choose a Bible before creating the sandbox job."
        return
      end

      result = Lulu::SandboxDemo.new(title: bible.title).call
      redirect_to admin_lulu_path, notice: "Sandbox print job ##{result.fetch("id")} created for “#{bible.title}.” No real order or charge was made."
    rescue Lulu::Client::Error, KeyError => error
      redirect_to admin_lulu_path, alert: error.message
    end
  end
end
