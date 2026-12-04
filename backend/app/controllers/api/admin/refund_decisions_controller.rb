# POST /api/admin/refund_requests/:refund_request_id/decision  { decision: "approved"|"rejected", decision_reason }
#
# 運営の最終判断（デモ）。承認 = 返金完了（デモ。実際の返金処理はしない）、却下 = 購入者の閲覧権限を回復。
# - Requires refund_decision_access (checked here; view-only operators get 403 and the attempt is logged).
# - Only while 運営審査中 (seller responded, or the seller deadline passed). Already decided → 409 (no double processing).
# - The decision reason is required; the operator and time are recorded on the request, its events, and the audit log.
module Api
  module Admin
    class RefundDecisionsController < BaseController
      before_action :require_refund_view_access!

      def create
        request = RefundRequest.find_by(id: params[:refund_request_id])
        return render json: { error: "返金申請が見つかりません。" }, status: :not_found unless request

        unless current_admin.refund_decision_access?
          audit!("refund_decision_rejected", request, { reason: "no_permission" })
          return render json: { error: "返金申請を判断する権限がありません。" }, status: :forbidden
        end

        decision = params[:decision].to_s
        request.decide!(admin: current_admin, decision: decision, reason: params[:decision_reason].to_s)
        audit!("decide_refund_request", request, { decision: decision, exception: request.exception?,
                                                   decision_reason: request.decision_reason })
        Notifier.refund_decided(request) # 通知（N1）: result to the buyer and the seller (no decision reason)
        message = decision == "approved" ? "承認しました。返金完了（デモ）として記録しました。実際の返金処理は行っていません。" : "却下しました。購入者の閲覧権限を回復しました。"
        render json: { message: message }
      rescue RefundRequest::InvalidTransition => e
        audit!("refund_decision_rejected", request, { reason: "invalid_state", message: e.message })
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end
    end
  end
end
