module Admin
  class FeedbacksController < BaseController
    def index
      @feedbacks = Feedback.includes(:user).order(created_at: :desc)
    end

    def update
      feedback = Feedback.find(params[:id])
      feedback.update!(feedback_params)
      redirect_to admin_requests_path, notice: "Contact request updated."
    end

    def destroy
      Feedback.find(params[:id]).destroy!
      redirect_to admin_requests_path, notice: "Contact request deleted."
    end

    private

    def feedback_params
      params.require(:feedback).permit(:status, :admin_response)
    end
  end
end
