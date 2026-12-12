# GET /api/admin/dashboard  ダッシュボード（4-2）
#   unit  day（日別） / month（月別）。from / to：日別は YYYY-MM-DD、月別は YYYY-MM（日本時間）。省略時は直近14日／6か月
#
# - current: ユーザー総数・停止中・直近7日の新規登録（今の状態）
# - users / transactions / payments: the period table (DashboardStats). Transactions and payments are demo orders.
# - 対応待ち（問い合わせ・通報・返金）: unchanged — inquiries and refunds only for operators with those permissions.
module Api
  module Admin
    class DashboardsController < BaseController
      def show
        stats, notice = DashboardStats.from_params(params)
        json = {
          users: {
            total: User.count,
            suspended: User.suspended.count,
            new_last_7_days: User.where(created_at: 7.days.ago..).count
          },
          period: { unit: stats.unit, from: stats.label(stats.from), to: stats.label(stats.to), notice: notice,
                    max_days: DashboardStats::MAX_DAYS, max_months: DashboardStats::MAX_MONTHS },
          user_stats: stats.users,
          transactions: stats.transactions,
          payments: stats.payments,
          payout_status_labels: DemoProgramAccess::PAYOUT_STATUS_LABELS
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
