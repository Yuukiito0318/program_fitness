# POST /api/admin/reviews/:review_id/removal  { removal_reason }  運営によるレビューの削除（V7）
#
# Logical delete: the body, rating, operator, time and reason are kept and remain visible to operators.
# The reason is required. Removing the same review twice is refused (409). Recorded in the audit log.
# No restore / hide / re-show operations exist (decided).
module Api
  module Admin
    class ReviewRemovalsController < BaseController
      def create
        review = Review.find_by(id: params[:review_id])
        return render json: { error: "レビューが見つかりません。" }, status: :not_found unless review

        review.remove_by_admin!(admin: current_admin, reason: params[:removal_reason].to_s)
        audit!("remove_review", review, { removal_reason: review.removal_reason, program_id: review.program_id })
        Notifier.review_removed(review) # 通知（N1）: the author (no removal reason, no reporter)
        render json: { message: "レビューを削除しました。この注文では再投稿できません。" }
      rescue Review::InvalidState => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end
    end
  end
end
