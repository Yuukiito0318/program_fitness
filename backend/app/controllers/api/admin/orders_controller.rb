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
# personal_info_access, the same rule as user management. Only the sale price is shown: no platform fee or
# seller share (decided: handled together with sales management later). No training log content.
module Api
  module Admin
    class OrdersController < BaseController
      PER_PAGE = 20
      REFUND_FILTERS = %w[none seller_reviewing operator_reviewing rejected refunded].freeze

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

        # Same rule as user management: nickname (partial); email (partial) only with personal_info_access;
        # user ID ("12" or "#12"), the same as the refund review list.
        def matching_user_ids(raw)
          q = raw.to_s.strip.first(100)
          conditions = [ "users.nickname ILIKE :p" ]
          conditions << "users.email_address ILIKE :p" if current_admin.personal_info_access?
          id = q[/\A#?(\d+)\z/, 1]&.to_i
          conditions << "users.id = :id" if id
          User.where(conditions.join(" OR "), p: "%#{User.sanitize_sql_like(q)}%", id: id).select(:id)
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def user_json(user)
          return nil unless user

          json = { id: user.id, nickname: user.nickname }
          json[:email_address] = user.email_address if current_admin.personal_info_access?
          json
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
