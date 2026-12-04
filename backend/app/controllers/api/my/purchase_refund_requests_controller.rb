# POST /api/my/purchases/:purchase_id/refund_request  { reason }  返金申請（購入完了から72時間以内）
#
# Demo: only the state changes (審査中・閲覧停止). No refund is processed and no payment / bank details
# are asked for or stored. Only the buyer's own purchases can be found (404 otherwise).
module Api
  module My
    class PurchaseRefundRequestsController < ApplicationController
      include PurchaseRefundJson

      rate_limit to: 10, within: 1.hour, only: :create, with: -> { render_rate_limited }

      def create
        access = current_user.demo_program_accesses.listable.find_by(id: params[:purchase_id])
        return render json: { error: "購入履歴が見つかりません。" }, status: :not_found unless access

        request = RefundRequest.submit_by_buyer!(access: access, reason: params[:reason].to_s)
        Notifier.refund_requested(request) # 通知（N1）: buyer (受付) and seller (届いた・対応期限)
        render json: { message: "返金申請を受け付けました。審査中はプログラムを閲覧できません。",
                       purchase: purchase_json(access.reload) }, status: :created
      rescue RefundRequest::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      rescue ActiveRecord::RecordNotUnique
        render json: { error: "この購入はすでに返金申請されています。" }, status: :conflict
      end
    end
  end
end
