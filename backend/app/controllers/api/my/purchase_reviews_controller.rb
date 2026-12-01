# The logged-in user's review of one of their demo orders.
#
# GET    /api/my/purchases/:purchase_id/review  投稿できるか・できない理由・投稿可能日・自分のレビュー
# POST   /api/my/purchases/:purchase_id/review  投稿 { review: { rating, body } }
# PATCH  /api/my/purchases/:purchase_id/review  編集 { review: { rating, body } }（「編集済み」になる）
# DELETE /api/my/purchases/:purchase_id/review  本人による削除（論理削除。返金審査中でも可）
#
# Only the user's own demo orders are found (404 otherwise). Demo orders exist only in development / test
# (DemoProgramAccess.listable), so reviews cannot be posted elsewhere. All conditions are checked here.
module Api
  module My
    class PurchaseReviewsController < ApplicationController
      include ReviewJson

      before_action :set_access

      def show
        render json: { review_state: review_state_json(@access) }
      end

      def create
        state = Review.posting_state(@access)
        return render json: { error: state[:message], code: state[:code] }, status: :conflict unless state[:ok]

        attrs = review_params
        review = @access.reviews.build(user: current_user, program_id: @access.program_id,
                                       rating: attrs[:rating], body: attrs[:body])
        if review.save
          render json: { message: "レビューを投稿しました。", review_state: review_state_json(@access.reload) }, status: :created
        else
          render json: { errors: review.errors.to_hash(true) }, status: :unprocessable_content
        end
      rescue ActiveRecord::RecordNotUnique
        render json: { error: "この注文のレビューは投稿済みです。", code: "already_reviewed" }, status: :conflict
      end

      def update
        review = own_active_review
        return render json: { error: "レビューが見つかりません。" }, status: :not_found unless review

        blocked = Review.blocked_by_access(@access)
        return render json: { error: blocked[:message], code: blocked[:code] }, status: :conflict if blocked

        attrs = review_params
        review.edit!(rating: attrs[:rating], body: attrs[:body])
        render json: { message: "レビューを更新しました。", review_state: review_state_json(@access) }
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end

      def destroy
        review = own_active_review
        return render json: { error: "レビューが見つかりません。" }, status: :not_found unless review

        review.delete_by_author!
        render json: { message: "レビューを削除しました。", review_state: review_state_json(@access) }
      end

      private
        def set_access
          @access = current_user.demo_program_accesses.listable.includes(:refund_request).find_by(id: params[:purchase_id])
          render json: { error: "購入履歴が見つかりません。" }, status: :not_found unless @access
        end

        def own_active_review
          @access.reviews.active.find_by(user_id: current_user.id)
        end

        def review_params
          params.expect(review: %i[rating body])
        end
    end
  end
end
