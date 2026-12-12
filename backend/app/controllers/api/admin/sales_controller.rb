# GET /api/admin/sales  運営の「決済・売上・支払い」：注文ごとの一覧（デモ注文。購入完了日時の新しい順・20件ずつ）
#   order_number  注文番号（部分一致）
#   seller        販売者のニックネーム（部分一致）・ユーザーID（"12" / "#12"）。メールアドレスは個人情報の閲覧権限がある運営者だけ
#   payout_status unpaid / held / refunded / paid
#   page
#
# Read only. Every enabled operator may view, the same as the purchase / sales history (assumption). totals are for
# every order that matches the filters.
module Api
  module Admin
    class SalesController < BaseController
      PER_PAGE = 20

      before_action :require_csv_export_access!, only: :export

      def index
        scope = filtered_orders
        total = scope.count
        page = [ params[:page].to_i, 1 ].max
        records = scope.includes(:seller, :refund_request, payout_item: :payout).order(purchased_at: :desc, id: :desc)
                       .offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        render json: {
          orders: records.map { |o| order_json(o) },
          totals: totals_json(scope),
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      # GET /api/admin/sales/export  CSV出力（4-1）
      def export
        scope = filtered_orders.includes(:seller, :refund_request, payout_item: :payout).order(purchased_at: :desc, id: :desc)
        send_admin_csv(list: "sales", scope: scope, columns: [
          { header: "注文番号", value: ->(o) { o.order_number } },
          { header: "購入完了日時", value: ->(o) { csv_time(o.purchased_at) } },
          { header: "プログラム名（購入時点）", value: ->(o) { o.title } },
          { header: "販売者ID", value: ->(r) { r.seller&.id } },
          { header: "販売者", value: ->(r) { csv_user_name(r.seller) } },
          { header: "販売者のメールアドレス", value: ->(r) { csv_user_email(r.seller) }, personal: true },
          { header: "支払い方法", value: ->(o) { o.payment_method_label } },
          { header: "販売価格（円）", value: ->(o) { o.price } },
          { header: "運営手数料（円）", value: ->(o) { o.platform_fee } },
          { header: "売上分（円）", value: ->(o) { o.seller_share } },
          { header: "決済手数料", value: ->(_o) { "未確定" } },
          { header: "支払いの状態", value: ->(o) { o.payout_status_label } },
          { header: "支払い日時（デモ）", value: ->(o) { csv_time(o.payout_item&.payout&.paid_at) } }
        ])
      end

      private
        def filtered_orders
          scope = DemoProgramAccess.listable
          if (q = params[:order_number].to_s.strip.first(100)).present?
            scope = scope.where("demo_program_accesses.order_number ILIKE ?", "%#{DemoProgramAccess.sanitize_sql_like(q)}%")
          end
          scope = scope.where(seller_id: matching_user_ids(params[:seller])) if params[:seller].present?
          status = params[:payout_status].to_s
          status.in?(DemoProgramAccess::PAYOUT_STATUS_LABELS.keys) ? scope.public_send(:"payout_#{status}") : scope
        end

        # Refunded orders count as 0 (the same rule as DemoProgramAccess#seller_share).
        def totals_json(scope)
          orders = scope.includes(:refund_request).to_a.reject(&:refunded?)
          { price: orders.sum { |o| o.price.to_i }, platform_fee: orders.sum(&:platform_fee), seller_share: orders.sum(&:seller_share) }
        end

        def order_json(o)
          {
            id: o.id, order_number: o.order_number, purchased_at: o.purchased_at.iso8601, program_title: o.title,
            seller: o.seller && admin_user_ref(o.seller), payment_method_label: o.payment_method_label,
            price: o.price, platform_fee: o.platform_fee, seller_share: o.seller_share,
            payout_status: o.payout_status, payout_status_label: o.payout_status_label,
            paid_at: o.payout_item&.payout&.paid_at&.iso8601,
            # Paid, and refunded afterwards: how to handle it is not decided (README), so it is only shown.
            refunded_after_payment: o.payout_item.present? && o.refunded?
          }
        end
    end
  end
end
