# Operator refund request management (返金審査管理・デモ).
#
# GET  /api/admin/refund_requests      一覧・検索（status / requested_from / requested_to / program / buyer / seller / exception / page）
# GET  /api/admin/refund_requests/:id  詳細（購入情報・理由・販売者の意見・期限・履歴）。閲覧は操作履歴に記録
# POST /api/admin/refund_requests      72時間経過後の例外申請の登録 { order_number, reason, exception_reason }
#
# Permissions (checked here on the server for every action):
#   viewing  : refund_view_access or refund_decision_access
#   exception: refund_decision_access
# Buyer / seller email addresses are shown and searchable only with the personal information permission.
module Api
  module Admin
    class RefundRequestsController < BaseController
      PER_PAGE = 20

      before_action :require_refund_view_access!
      before_action :require_refund_decision_access!, only: :create
      before_action :require_csv_export_access!, only: :export
      before_action :set_request, only: :show

      def index
        requests = filtered_requests
        total = requests.count
        page = [ params[:page].to_i, 1 ].max
        records = requests.includes(:buyer, :seller, :demo_program_access)
                          .order(requested_at: :desc, id: :desc)
                          .offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        now = Time.current
        render json: {
          refund_requests: records.map { |r| summary_json(r, now) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      # GET /api/admin/refund_requests/export  CSV出力（4-1。返金申請を閲覧できる運営者だけ）
      def export
        now = Time.current
        scope = filtered_requests.includes(:buyer, :seller, :demo_program_access).order(requested_at: :desc, id: :desc)
        send_admin_csv(list: "refund_requests", scope: scope, columns: [
          { header: "返金申請ID", value: ->(r) { r.id } },
          { header: "状態", value: ->(r) { r.current_status_label(now) } },
          { header: "72時間経過後の例外申請", value: ->(r) { csv_yes(r.exception?) } },
          { header: "注文番号", value: ->(r) { r.demo_program_access.order_number } },
          { header: "プログラム名（購入時点）", value: ->(r) { r.demo_program_access.title } },
          { header: "販売価格（円）", value: ->(r) { r.demo_program_access.price } },
          { header: "購入者ID", value: ->(r) { r.buyer&.id } },
          { header: "購入者", value: ->(r) { csv_user_name(r.buyer) } },
          { header: "購入者のメールアドレス", value: ->(r) { csv_user_email(r.buyer) }, personal: true },
          { header: "販売者ID", value: ->(r) { r.seller&.id } },
          { header: "販売者", value: ->(r) { csv_user_name(r.seller) } },
          { header: "販売者のメールアドレス", value: ->(r) { csv_user_email(r.seller) }, personal: true },
          { header: "購入完了日時", value: ->(r) { csv_time(r.demo_program_access.purchased_at) } },
          { header: "申請日時", value: ->(r) { csv_time(r.requested_at) } },
          { header: "販売者の対応期限", value: ->(r) { csv_time(r.seller_deadline_at) } },
          { header: "販売者の意見の送信", value: ->(r) { csv_yes(r.seller_responded_at.present?) } },
          { header: "判断", value: ->(r) { { "approved" => "承認", "rejected" => "却下" }[r.decision] } },
          { header: "判断日時", value: ->(r) { csv_time(r.decided_at) } }
        ])
      end

      def show
        audit!("view_refund_request", @request, { personal_info_visible: current_admin.personal_info_access? })
        render json: { refund_request: detail_json(@request) }
      end

      def create
        order_number = params[:order_number].to_s.strip.upcase
        access = DemoProgramAccess.listable.find_by(order_number: order_number)
        unless access
          return render json: { errors: { "order_number" => [ "注文番号に一致する購入が見つかりません" ] } },
                        status: :unprocessable_content
        end

        request = RefundRequest.create_exception!(access: access, reason: params[:reason].to_s,
                                                  exception_reason: params[:exception_reason].to_s, admin: current_admin)
        audit!("register_refund_exception", request, { order_number: order_number })
        Notifier.refund_requested(request) # 通知（N1）: buyer (例外申請の登録) and seller (届いた・対応期限)
        render json: { message: "例外申請を登録しました。販売者の対応期限の後、または販売者の対応申請の後に判断できます。",
                       refund_request: detail_json(request.reload) }, status: :created
      rescue RefundRequest::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      rescue ActiveRecord::RecordNotUnique
        render json: { error: "この購入はすでに返金申請されています。" }, status: :conflict
      end

      private
        def set_request
          @request = RefundRequest.includes(:buyer, :seller, :demo_program_access, :decided_by, :exception_by, :events)
                                  .find_by(id: params[:id])
          render json: { error: "返金申請が見つかりません。" }, status: :not_found unless @request
        end

        def filtered_requests
          now = Time.current
          scope = RefundRequest.all
          scope = case params[:status]
          when "seller_reviewing" then scope.awaiting_seller(now)
          when "operator_reviewing" then scope.awaiting_operator(now)
          when "rejected", "refunded" then scope.where(status: params[:status])
          else scope
          end
          scope = scope.where(exception: true) if params[:exception] == "1"
          if (from = parse_date(params[:requested_from]))
            scope = scope.where(requested_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:requested_to]))
            scope = scope.where(requested_at: ..to.end_of_day)
          end
          if (q = params[:program].to_s.strip.first(100)).present?
            pattern = "%#{RefundRequest.sanitize_sql_like(q)}%"
            scope = scope.where(demo_program_access_id: DemoProgramAccess.where(
              "demo_program_accesses.snapshot->>'title' ILIKE :p OR demo_program_accesses.order_number ILIKE :p", p: pattern
            ).select(:id))
          end
          scope = scope.where(buyer_id: matching_user_ids(params[:buyer])) if params[:buyer].present?
          scope = scope.where(seller_id: matching_user_ids(params[:seller])) if params[:seller].present?
          scope
        end

        # Nickname (partial), user ID ("12" or "#12"), and email (partial; personal info permission only).
        def matching_user_ids(raw)
          q = raw.to_s.strip.first(100)
          pattern = "%#{User.sanitize_sql_like(q)}%"
          conditions = [ "users.nickname ILIKE :p" ]
          conditions << "users.email_address ILIKE :p" if current_admin.personal_info_access?
          scope = User.where(conditions.join(" OR "), p: pattern)
          scope = scope.or(User.where(id: Regexp.last_match(1).to_i)) if q =~ /\A#?(\d+)\z/
          scope.select(:id)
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

        def summary_json(r, now)
          access = r.demo_program_access
          {
            id: r.id,
            status: r.current_status(now),
            status_label: r.current_status_label(now),
            direct_review: r.direct_review?(now),
            exception: r.exception?,
            order_number: access.order_number,
            program_title: access.title,
            price: access.price,
            buyer: user_json(r.buyer),
            seller: user_json(r.seller),
            purchased_at: access.purchased_at.iso8601,
            requested_at: r.requested_at.iso8601,
            seller_deadline_at: r.seller_deadline_at.iso8601,
            responded: r.seller_responded_at.present?,
            decision: r.decision,
            decided_at: r.decided_at&.iso8601
          }
        end

        def detail_json(r)
          now = Time.current
          access = r.demo_program_access
          admin_names = AdminUser.where(id: r.events.select { |e| e.actor_type == "admin" }.map(&:actor_id)).pluck(:id, :name).to_h
          summary_json(r, now).merge(
            program_id: access.program_id,
            payment_method_label: access.payment_method_label,
            purchase_deadline_at: access.refund_deadline_at.iso8601,
            within_purchase_window: r.within_purchase_window?,
            viewing_blocked: r.blocks_viewing?,
            reason: r.reason,
            exception_reason: r.exception_reason,
            exception_by: r.exception_by&.name,
            seller_opinion: r.seller_opinion,
            seller_responded_at: r.seller_responded_at&.iso8601,
            seller_deadline_passed: r.seller_deadline_passed?(now),
            decision_reason: r.decision_reason,
            decided_by: r.decided_by&.name,
            refunded_at: r.refunded_at&.iso8601,
            decidable: r.decidable?(now),
            can_decide: current_admin.refund_decision_access?,
            personal_info_visible: current_admin.personal_info_access?,
            events: r.events.map do |e|
              actor = case e.actor_type
              when "buyer" then "購入者"
              when "seller" then "販売者"
              when "system" then "システム"
              else admin_names[e.actor_id] || "運営者##{e.actor_id}"
              end
              { id: e.id, action: e.action, action_label: e.action_label, actor: actor, created_at: e.created_at.iso8601 }
            end
          )
        end
    end
  end
end
