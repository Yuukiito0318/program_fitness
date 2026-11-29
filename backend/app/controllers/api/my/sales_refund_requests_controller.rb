# Refund requests for programs the logged-in user sold (販売者側).
#
# GET  /api/my/sales_refund_requests              一覧（自分が販売したプログラムの申請のみ）
# GET  /api/my/sales_refund_requests/:id          詳細
# POST /api/my/sales_refund_requests/:id/respond  { seller_opinion }  運営への意見・対応申請（対応期限内のみ）
#
# Every query is scoped to seller_id = current_user, so another seller's request is never found (404).
# No buyer information is returned (no nickname, email, card or bank details): only the order and the reason.
module Api
  module My
    class SalesRefundRequestsController < ApplicationController
      before_action :set_request, only: %i[show respond]

      def index
        requests = current_user.sales_refund_requests.includes(:demo_program_access).order(requested_at: :desc, id: :desc)
        now = Time.current
        render json: { refund_requests: requests.map { |r| seller_json(r, now) } }
      end

      def show
        render json: { refund_request: seller_json(@request, Time.current, detail: true) }
      end

      def respond
        @request.respond_by_seller!(opinion: params[:seller_opinion].to_s)
        render json: { message: "運営へ意見・対応申請を送信しました。運営が最終判断します。",
                       refund_request: seller_json(@request.reload, Time.current, detail: true) }
      rescue RefundRequest::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end

      private
        def set_request
          @request = current_user.sales_refund_requests.includes(:demo_program_access).find_by(id: params[:id])
          render json: { error: "返金申請が見つかりません。" }, status: :not_found unless @request
        end

        def seller_json(r, now, detail: false)
          access = r.demo_program_access
          json = {
            id: r.id,
            status: r.current_status(now),
            status_label: r.current_status_label(now),
            order_number: access.order_number,
            program_title: access.title,
            price: access.price,
            purchased_at: access.purchased_at.iso8601,
            requested_at: r.requested_at.iso8601,
            seller_deadline_at: r.seller_deadline_at.iso8601,
            seller_deadline_passed: r.seller_deadline_passed?(now),
            can_respond: r.seller_can_respond?(now),
            responded: r.seller_responded_at.present?,
            direct_review: r.direct_review?(now),
            exception: r.exception?,
            decision: r.decision,
            decided_at: r.decided_at&.iso8601
          }
          return json unless detail

          json.merge(reason: r.reason, seller_opinion: r.seller_opinion, seller_responded_at: r.seller_responded_at&.iso8601)
        end
    end
  end
end
