# 運営操作履歴（A3）. Read only — there are no update / destroy routes, and AdminAuditLog refuses changes too.
# Only operators with operator_management_access.
#
# GET /api/admin/audit_logs      一覧（新しい順・50件ずつ）
#   admin_user_id  運営者 / action  操作の種類 / from, to  期間（YYYY-MM-DD） / target_type, target_id  対象
# GET /api/admin/audit_logs/:id  詳細（記録した内容 metadata をそのまま表示）
#
# metadata may contain what operators typed (suspension / removal / decision reasons, internal notes) and order
# numbers, but no passwords or tokens. Email addresses and birth dates are not recorded in it.
module Api
  module Admin
    class AuditLogsController < BaseController
      PER_PAGE = 50
      TARGET_TYPES = {
        "User" => "ユーザー", "AdminUser" => "運営者", "Program" => "プログラム", "Review" => "レビュー",
        "Report" => "通報", "Inquiry" => "問い合わせ", "RefundRequest" => "返金申請", "DemoProgramAccess" => "デモ注文",
        "Payout" => "支払い（デモ）", "NewsArticle" => "ニュース", "Announcement" => "お知らせ", "AdminAuditLog" => "操作履歴"
      }.freeze

      before_action :require_operator_management_access!

      def index
        logs = AdminAuditLog.includes(:admin_user).order(created_at: :desc, id: :desc)
        logs = logs.where(admin_user_id: params[:admin_user_id]) if params[:admin_user_id].present?
        logs = logs.where(action: params[:action_type]) if AdminAuditLog::ACTIONS.key?(params[:action_type])
        logs = logs.where(target_type: params[:target_type]) if TARGET_TYPES.key?(params[:target_type])
        logs = logs.where(target_id: params[:target_id].to_s.delete_prefix("#")) if params[:target_id].to_s.match?(/\A#?\d+\z/)
        if (from = parse_date(params[:from]))
          logs = logs.where(created_at: from.beginning_of_day..)
        end
        if (to = parse_date(params[:to]))
          logs = logs.where(created_at: ..to.end_of_day)
        end

        total = logs.count
        page = [ params[:page].to_i, 1 ].max
        records = logs.offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
        render json: {
          audit_logs: records.map { |log| log_json(log) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil,
          filter_options: {
            actions: AdminAuditLog::ACTIONS.map { |key, label| { value: key, label: label } },
            target_types: TARGET_TYPES.map { |key, label| { value: key, label: label } },
            admin_users: AdminUser.order(:id).map { |a| { value: a.id, label: a.name } }
          }
        }
      end

      def show
        log = AdminAuditLog.includes(:admin_user).find_by(id: params[:id])
        return render json: { error: "履歴が見つかりません。" }, status: :not_found unless log

        audit!("view_audit_log", log) # P6: opening a detail is recorded (the list is not)
        render json: { audit_log: log_json(log).merge(metadata: log.metadata, ip_address: log.ip_address) }
      end

      private
        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def log_json(log)
          {
            id: log.id,
            created_at: log.created_at.iso8601,
            admin_user: { id: log.admin_user_id, name: log.admin_user.name },
            action: log.action,
            action_label: log.action_label || log.action,
            target_type: log.target_type,
            target_type_label: TARGET_TYPES[log.target_type],
            target_id: log.target_id,
            target_label: target_label(log),
            target_path: target_path(log)
          }
        end

        # Short label of the target (no email address or other personal information).
        def target_label(log)
          return nil unless log.target_type && log.target_id

          base = "#{TARGET_TYPES[log.target_type] || log.target_type} ##{log.target_id}"
          name = case log.target
          when User then admin_display_name(log.target)
          when AdminUser then log.target.name
          when Program, NewsArticle, Announcement then log.target.title
          when Inquiry then log.target.subject
          when DemoProgramAccess then log.target.order_number
          end
          name.present? ? "#{base}（#{name}）" : base
        rescue ActiveRecord::RecordNotFound
          base
        end

        # Operator screen of the target, when there is one.
        def target_path(log)
          return nil unless log.target_id

          {
            "User" => "/admin/users", "AdminUser" => "/admin/operators", "Program" => "/admin/programs",
            "Review" => "/admin/reviews", "Report" => "/admin/reports", "Inquiry" => "/admin/inquiries",
            "RefundRequest" => "/admin/refunds", "DemoProgramAccess" => "/admin/orders", "NewsArticle" => "/admin/news",
            "Announcement" => "/admin/announcements", "AdminAuditLog" => "/admin/audit-logs"
          }[log.target_type]&.then { |base| "#{base}/#{log.target_id}" }
        end
    end
  end
end
