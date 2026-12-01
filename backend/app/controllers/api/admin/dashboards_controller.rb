# GET /api/admin/dashboard  ユーザー総数・停止中ユーザー数・対応待ち（問い合わせ・返金審査。権限のある運営者のみ）
# (The spec's transactions / payments items are not implemented yet.)
module Api
  module Admin
    class DashboardsController < BaseController
      def show
        json = {
          users: {
            total: User.count,
            suspended: User.suspended.count,
            new_last_7_days: User.where(created_at: 7.days.ago..).count
          }
        }
        # Spec (対応待ち): 未対応問い合わせの件数 — only for operators who may handle inquiries.
        if current_admin.inquiry_management_access?
          json[:inquiries] = { open: Inquiry.open.count, in_progress: Inquiry.in_progress.count }
        end
        # Spec (対応待ち): 未対応通報の件数 — every operator may handle reports (R8).
        json[:reports] = { open: Report.open.count, in_progress: Report.in_progress.count }
        # Spec (対応待ち): 審査待ち返金の件数 — only for operators who may view refund requests.
        if current_admin.can_view_refunds?
          now = Time.current
          json[:refunds] = { awaiting_operator: RefundRequest.awaiting_operator(now).count,
                             awaiting_seller: RefundRequest.awaiting_seller(now).count }
        end
        render json: json
      end
    end
  end
end
