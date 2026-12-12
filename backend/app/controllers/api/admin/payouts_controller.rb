# 販売者への支払い（デモ。段階3 3-2）. No money moves: state only.
#
# GET  /api/admin/payouts  支払い対象（週ごと・販売者ごとの合計）と、支払いの記録（新しい順・20件ずつ。page）
# POST /api/admin/payouts  「支払済み（デモ）」を記録する { seller_id, week_start: "YYYY-MM-DD", order_ids: [] }
#
# Viewing: every enabled operator. Recording: payout_management_access (403 otherwise). Recorded in the audit log, and the
# seller is notified.
module Api
  module Admin
    class PayoutsController < BaseController
      before_action :require_payout_management_access!, only: :create

      def index
        page = [ params[:page].to_i, 1 ].max
        total = Payout.count
        records = Payout.includes(:seller, :recorded_by).order(paid_at: :desc, id: :desc)
                        .offset((page - 1) * Payout::PER_PAGE).limit(Payout::PER_PAGE)
        render json: {
          schedule: PayoutSchedule.description,
          can_record: current_admin.payout_management_access?,
          targets: Payout.targets.map { |t| target_json(t) },
          payouts: records.map { |p| payout_json(p) },
          total: total, page: page, per_page: Payout::PER_PAGE, total_pages: (total.to_f / Payout::PER_PAGE).ceil
        }
      end

      def create
        seller = User.find_by(id: params[:seller_id])
        week_start = Date.iso8601(params[:week_start].to_s)
        return render json: { error: "販売者が見つかりません。" }, status: :not_found unless seller

        payout = nil
        Payout.transaction do
          payout = Payout.record!(admin: current_admin, seller: seller, week_start: week_start, order_ids: Array(params[:order_ids]))
          audit!("record_payout", payout, { seller_id: seller.id, week_start: payout.week_start.iso8601, week_end: payout.week_end.iso8601,
                                            amount: payout.amount, orders_count: payout.orders_count })
        end
        Notifier.payout_recorded(payout)
        render json: { message: "支払済み（デモ）として記録しました。実際の支払いは行っていません。", payout: payout_json(payout) }, status: :created
      rescue Date::Error
        render json: { error: "週の指定が正しくありません。" }, status: :unprocessable_content
      rescue Payout::NotPayable => e
        render json: { error: e.message }, status: :conflict
      end

      private
        def target_json(t)
          { seller: admin_user_ref(t.seller), week_start: t.week_start.iso8601, week_end: PayoutSchedule.week_end(t.week_start).iso8601,
            payment_date: PayoutSchedule.payment_date(t.week_start).iso8601, due: t.due?, amount: t.amount,
            order_ids: t.orders.map(&:id).sort }
        end

        def payout_json(p)
          { id: p.id, seller: admin_user_ref(p.seller), week_start: p.week_start.iso8601, week_end: p.week_end.iso8601,
            orders_count: p.orders_count, amount: p.amount, paid_at: p.paid_at.iso8601, recorded_by: p.recorded_by.name }
        end
    end
  end
end
