# 販売者の売上管理（デモ。段階3 3-1）: the logged-in user's own sales only.
#
# GET /api/my/sales         商品別の販売数・売上分、保留中の額、受取予定額、支払履歴
# GET /api/my/sales/orders  注文ごとの明細（購入完了日時の新しい順・20件ずつ）
#
# No buyer information is returned: only the order number and times. The payment service's fee is not known, so amounts
# are before that fee (the screen says 未確定).
module Api
  module My
    class SalesController < ApplicationController
      PER_PAGE = 20

      def show
        orders = own_orders.order(:purchased_at, :id).to_a
        by_status = orders.group_by(&:payout_status)
        upcoming = upcoming_json(by_status.fetch("unpaid", []))
        next_date = PayoutSchedule.next_payment_date
        render json: {
          schedule: PayoutSchedule.description,
          summary: {
            seller_share_total: total(orders),
            held: total(by_status.fetch("held", [])),
            next_payment_date: next_date.iso8601,
            # 次の支払いの対象: every unpaid week whose payment day has come by then (including overdue ones)
            next_payment_amount: upcoming.select { |u| u[:payment_date] <= next_date.iso8601 }.sum { |u| u[:amount] },
            later_amount: upcoming.select { |u| u[:payment_date] > next_date.iso8601 }.sum { |u| u[:amount] }
          },
          products: products_json(orders),
          upcoming: upcoming,
          payouts: payouts_json
        }
      end

      def orders
        scope = own_orders
        total = scope.count
        page = [ params[:page].to_i, 1 ].max
        records = scope.order(purchased_at: :desc, id: :desc).offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        render json: {
          orders: records.map { |o| order_json(o) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      private
        def own_orders
          DemoProgramAccess.listable.where(seller_id: current_user.id)
                           .includes(:refund_request, :program, payout_item: :payout)
        end

        def total(orders) = orders.sum(&:seller_share)

        def products_json(orders)
          orders.group_by { |o| o.program_id || o.title }.values.map do |list|
            program = list.last.program
            {
              program_id: program&.id,
              title: program&.title || list.last.title,
              status_label: program&.status_label || "削除済み",
              sold_count: list.size,
              refunded_count: list.count(&:refunded?),
              seller_share: total(list)
            }
          end.sort_by { |p| [ -p[:seller_share], p[:title] ] }
        end

        def upcoming_json(unpaid)
          unpaid.group_by { |o| PayoutSchedule.week_start(o.purchased_at) }.sort.map do |week, list|
            { week_start: week.iso8601, week_end: PayoutSchedule.week_end(week).iso8601,
              payment_date: PayoutSchedule.payment_date(week).iso8601, orders_count: list.size, amount: total(list) }
          end
        end

        def payouts_json
          Payout.where(seller_id: current_user.id).order(paid_at: :desc, id: :desc).map do |p|
            { id: p.id, week_start: p.week_start.iso8601, week_end: p.week_end.iso8601, orders_count: p.orders_count,
              amount: p.amount, paid_at: p.paid_at.iso8601 }
          end
        end

        def order_json(o)
          { order_number: o.order_number, purchased_at: o.purchased_at.iso8601, program_title: o.title, price: o.price,
            platform_fee: o.platform_fee, seller_share: o.seller_share, payout_status: o.payout_status,
            payout_status_label: o.payout_status_label, paid_at: o.payout_item&.payout&.paid_at&.iso8601 }
        end
    end
  end
end
