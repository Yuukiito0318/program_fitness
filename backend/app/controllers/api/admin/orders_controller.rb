# Operator view of purchases / sales (購入・販売履歴). READ ONLY — there is no API to change, cancel or refund
# an order here. Data: development-only demo orders (DemoProgramAccess.listable is empty outside development/test).
#
# GET /api/admin/orders      一覧・検索（20件ずつ。購入完了日時の新しい順）
#   order_number   注文番号（部分一致）
#   program        プログラム名（購入時点の内容 snapshot から。部分一致）
#   buyer / seller ニックネーム（部分一致。個人情報の閲覧権限がある運営者はメールアドレスも）、またはユーザーID（"12" / "#12"）— ユーザー管理と同じ基準
#   buyer_id / seller_id  ユーザーID（完全一致。運営のユーザー詳細からの導線用）
#   program_id     プログラムID（完全一致。商品管理の詳細からの導線用）
#   purchased_from / purchased_to  購入完了日（YYYY-MM-DD）
#   payment_method card / konbini（デモの表示ラベル）
#   refund         none（申請なし） / seller_reviewing / operator_reviewing / rejected / refunded
#   page
# GET /api/admin/orders/:id  詳細（閲覧を操作履歴に記録）
#
# Every enabled operator may view (no extra permission). Email addresses are returned only to operators with
# personal_info_access, the same rule as user management. Only the sale price is shown: the platform fee and
# the seller's share are on 決済・売上・支払い (Api::Admin::SalesController). No training log content.
module Api
  module Admin
    class OrdersController < BaseController
      PER_PAGE = 20
      REFUND_FILTERS = %w[none seller_reviewing operator_reviewing rejected refunded].freeze

      before_action :require_csv_export_access!, only: :export

      def index
        orders = filtered_orders
        total = orders.count
        page = [ params[:page].to_i, 1 ].max
        records = orders.includes(:user, :seller, :refund_request, :program)
                        .order(purchased_at: :desc, id: :desc)
                        .offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        now = Time.current
        render json: {
          orders: records.map { |o| summary_json(o, now) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      VIEWING_LABELS = { "viewable" => "閲覧可", "blocked_refund_review" => "返金審査中のため停止",
                         "blocked_refunded" => "返金完了で停止", "blocked_admin_suspended" => "運営の販売停止のため停止",
                         "revoked" => "取り消し済み" }.freeze

      # GET /api/admin/orders/export  CSV出力（4-1）
      def export
        now = Time.current
        scope = filtered_orders.includes(:user, :seller, :refund_request, :program).order(purchased_at: :desc, id: :desc)
        send_admin_csv(list: "orders", scope: scope, columns: [
          { header: "注文番号", value: ->(o) { o.order_number } },
          { header: "購入完了日時", value: ->(o) { csv_time(o.purchased_at) } },
          { header: "プログラム名（購入時点）", value: ->(o) { o.title } },
          { header: "ジャンル（購入時点）", value: ->(o) { o.genre_label } },
          { header: "購入者ID", value: ->(r) { r.user&.id } },
          { header: "購入者", value: ->(r) { csv_user_name(r.user) } },
          { header: "購入者のメールアドレス", value: ->(r) { csv_user_email(r.user) }, personal: true },
          { header: "販売者ID", value: ->(r) { r.seller&.id } },
          { header: "販売者", value: ->(r) { csv_user_name(r.seller) } },
          { header: "販売者のメールアドレス", value: ->(r) { csv_user_email(r.seller) }, personal: true },
          { header: "販売価格（円）", value: ->(o) { o.price } },
          { header: "支払い方法", value: ->(o) { o.payment_method_label } },
          { header: "返金の状態", value: ->(o) { o.refund_request ? o.refund_request.current_status_label(now) : "申請なし" } },
          { header: "閲覧の状態", value: ->(o) { VIEWING_LABELS[viewing_state(o)] } }
        ])
      end

      def show
        order = DemoProgramAccess.listable.includes(:user, :seller, :program, :refund_request).find_by(id: params[:id])
        return render json: { error: "注文が見つかりません。" }, status: :not_found unless order

        audit!("view_order", order, { personal_info: current_admin.personal_info_access? })
        render json: { order: detail_json(order) }
      end

      private
        def filtered_orders
          scope = DemoProgramAccess.listable
          if (q = params[:order_number].to_s.strip.first(100)).present?
            scope = scope.where("demo_program_accesses.order_number ILIKE ?", "%#{DemoProgramAccess.sanitize_sql_like(q)}%")
          end
          if (q = params[:program].to_s.strip.first(100)).present?
            scope = scope.where("demo_program_accesses.snapshot->>'title' ILIKE ?", "%#{DemoProgramAccess.sanitize_sql_like(q)}%")
          end
          scope = scope.where(user_id: matching_user_ids(params[:buyer])) if params[:buyer].present?
          scope = scope.where(seller_id: matching_user_ids(params[:seller])) if params[:seller].present?
          scope = scope.where(program_id: params[:program_id].to_i) if params[:program_id].present?
          scope = scope.where(user_id: params[:buyer_id].to_i) if params[:buyer_id].present?
          scope = scope.where(seller_id: params[:seller_id].to_i) if params[:seller_id].present?
          if (from = parse_date(params[:purchased_from]))
            scope = scope.where(purchased_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:purchased_to]))
            scope = scope.where(purchased_at: ..to.end_of_day)
          end
          if DemoProgramAccess::PAYMENT_METHODS.key?(params[:payment_method])
            scope = scope.where(payment_method: params[:payment_method])
          end
          filter_by_refund(scope, params[:refund])
        end

        # Uses the refund request scopes, so "運営審査中" includes requests past the seller deadline (same as the refund screens).
        def filter_by_refund(scope, value)
          return scope unless REFUND_FILTERS.include?(value)
          return scope.where.not(id: RefundRequest.select(:demo_program_access_id)) if value == "none"

          now = Time.current
          requests = case value
          when "seller_reviewing" then RefundRequest.awaiting_seller(now)
          when "operator_reviewing" then RefundRequest.awaiting_operator(now)
          else RefundRequest.where(status: value)
          end
          scope.where(id: requests.select(:demo_program_access_id))
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def user_json(user)
          return nil unless user

          admin_user_ref(user) # F5: withdrawn / erased users are shown as such (BaseController)
        end

        # Viewing state from the existing model rules (no new rule here).
        def viewing_state(order)
          return "revoked" if order.revoked_at
          return "blocked_refunded" if order.refund_request&.refunded?
          return "blocked_admin_suspended" if order.program_admin_suspended?
          return "blocked_refund_review" if order.view_blocked_by_refund?

          "viewable"
        end

        def refund_json(order, now)
          request = order.refund_request
          return nil unless request

          json = { status: request.current_status(now), status_label: request.current_status_label(now),
                   requested_at: request.requested_at.iso8601 }
          # Link to the refund review only for operators who may view refund requests.
          json[:id] = request.id if current_admin.can_view_refunds?
          json
        end

        def summary_json(order, now)
          {
            id: order.id,
            order_number: order.order_number,
            purchased_at: order.purchased_at.iso8601,
            program_title: order.title,
            buyer: user_json(order.user),
            seller: user_json(order.seller),
            price: order.price,
            payment_method: order.payment_method,
            payment_method_label: order.payment_method_label,
            refund: refund_json(order, now),
            viewing_state: viewing_state(order)
          }
        end

        def detail_json(order)
          snapshot = order.snapshot
          days = order.days
          program = {
            id: order.program_id,
            deleted: order.program.nil?,
            title: snapshot["title"],
            # D1: the purchase-time genre (orders made before genres existed are 筋トレ)
            genre: order.genre,
            genre_label: order.genre_label,
            category: snapshot["category"],
            days_count: days.size,
            exercises_count: days.sum { |d| Array(d["exercises"]).size }
          }
          # Only when recorded in the snapshot (demo orders granted before 2026-11-30 do not have them).
          %w[duration_value duration_unit split_method].each do |k|
            program[k.to_sym] = snapshot[k] if snapshot.key?(k)
          end
          summary_json(order, Time.current).merge(
            program: program,
            personal_info_visible: current_admin.personal_info_access?,
            can_view_refunds: current_admin.can_view_refunds?
          )
        end
    end
  end
end
