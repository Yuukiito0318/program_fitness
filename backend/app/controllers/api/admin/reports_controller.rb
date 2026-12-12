# Operator report management (通報管理).
#
# GET   /api/admin/reports      一覧・検索（20件ずつ。通報日時の新しい順）
#   status          open / in_progress / resolved / no_action
#   target_kind     program / review / user
#   reason_category inappropriate / dangerous / misleading / copyright / harassment / spam / other
#   created_from / created_to  通報日（YYYY-MM-DD）
#   reporter / reported  ニックネーム（部分一致）・ユーザーID（"12" / "#12"）。個人情報の閲覧権限がある運営者はメールアドレスも
#   reporter_id / reported_user_id  ユーザーID（完全一致。運営のユーザー詳細からの導線用）
#   page
# GET   /api/admin/reports/:id  詳細（通報時点の内容・今の対象の状態・同じ対象へのほかの通報・履歴）。閲覧は操作履歴に記録
# PATCH /api/admin/reports/:id  対応状況の変更 { status, note }（R6。対応済み・対応不要はメモ必須）
#
# R8: every enabled operator may view and change (no extra permission). Emails only with personal_info_access.
# Changing a report never changes its target: deletion / suspension is done on the review / product / user screens.
module Api
  module Admin
    class ReportsController < BaseController
      before_action :set_report, only: %i[show update]
      before_action :require_csv_export_access!, only: :export

      def index
        reports = filtered_reports
        total = reports.count
        page = [ params[:page].to_i, 1 ].max
        records = reports.includes(:reporter, :reported_user).order(created_at: :desc, id: :desc)
                         .offset((page - 1) * Report::PER_PAGE).limit(Report::PER_PAGE)
        render json: {
          reports: records.map { |r| summary_json(r) },
          total: total, page: page, per_page: Report::PER_PAGE, total_pages: (total.to_f / Report::PER_PAGE).ceil
        }
      end

      # GET /api/admin/reports/export  CSV出力（4-1）
      def export
        scope = filtered_reports.includes(:reporter, :reported_user).order(created_at: :desc, id: :desc)
        send_admin_csv(list: "reports", scope: scope, columns: [
          { header: "通報ID", value: ->(r) { r.id } },
          { header: "対応状況", value: ->(r) { r.status_label } },
          { header: "対象の種類", value: ->(r) { Report::TARGET_KINDS[r.target_kind] } },
          { header: "対象", value: ->(r) { target_label(r) } },
          { header: "理由", value: ->(r) { r.reason_label } },
          { header: "通報者ID", value: ->(r) { r.reporter&.id } },
          { header: "通報者", value: ->(r) { csv_user_name(r.reporter) } },
          { header: "通報者のメールアドレス", value: ->(r) { csv_user_email(r.reporter) }, personal: true },
          { header: "通報されたユーザーID", value: ->(r) { r.reported_user&.id } },
          { header: "通報されたユーザー", value: ->(r) { csv_user_name(r.reported_user) } },
          { header: "通報されたユーザーのメールアドレス", value: ->(r) { csv_user_email(r.reported_user) }, personal: true },
          { header: "通報日時", value: ->(r) { csv_time(r.created_at) } }
        ])
      end

      def show
        audit!("view_report", @report, { personal_info: current_admin.personal_info_access? })
        render json: { report: detail_json(@report) }
      end

      def update
        from = @report.status
        @report.change_status!(admin: current_admin, to: params[:status].to_s, note: params[:note])
        audit!("update_report", @report, { from: from, to: @report.status, note: @report.events.last&.note })
        # 通知（N1）: the reporter, when handling is over (resolved / no_action look the same: R7)
        Notifier.report_closed(@report) if Report::NOTE_REQUIRED.include?(@report.status)
        render json: { message: "対応状況を「#{@report.status_label}」に変更しました。", report: detail_json(@report.reload) }
      rescue Report::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue Report::NoteInvalid => e
        render json: { errors: e.errors }, status: :unprocessable_content
      end

      private
        def set_report
          @report = Report.includes(:reporter, :reported_user, :program, :review, events: :admin_user).find_by(id: params[:id])
          render json: { error: "通報が見つかりません。" }, status: :not_found unless @report
        end

        def filtered_reports
          scope = Report.all
          scope = scope.where(status: params[:status]) if Report.statuses.key?(params[:status])
          scope = scope.where(target_kind: params[:target_kind]) if Report::TARGET_KINDS.key?(params[:target_kind])
          scope = scope.where(reason_category: params[:reason_category]) if Report::REASON_CATEGORIES.key?(params[:reason_category])
          if (from = parse_date(params[:created_from]))
            scope = scope.where(created_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:created_to]))
            scope = scope.where(created_at: ..to.end_of_day)
          end
          scope = scope.where(reporter_id: matching_user_ids(params[:reporter])) if params[:reporter].present?
          scope = scope.where(reported_user_id: matching_user_ids(params[:reported])) if params[:reported].present?
          scope = scope.where(reporter_id: params[:reporter_id].to_i) if params[:reporter_id].present?
          scope = scope.where(reported_user_id: params[:reported_user_id].to_i) if params[:reported_user_id].present?
          scope
        end

        # Same rule as user management: nickname (partial), user ID ("12" / "#12"), email only with personal_info_access.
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
          admin_user_ref(user, with_suspended: true) # F5: withdrawn / erased users are shown as such (BaseController)
        end

        def summary_json(report)
          {
            id: report.id,
            status: report.status,
            status_label: report.status_label,
            target_kind: report.target_kind,
            target_kind_label: Report::TARGET_KINDS[report.target_kind],
            context_label: report.context && Report::CONTEXTS[report.context],
            target_label: target_label(report),
            reason_category: report.reason_category,
            reason_label: report.reason_label,
            reporter: user_json(report.reporter),
            reported_user: user_json(report.reported_user),
            created_at: report.created_at.iso8601
          }
        end

        def target_label(report)
          s = report.snapshot
          case report.target_kind
          when "program" then s["title"]
          when "review" then "「#{s['program_title']}」へのレビュー（★#{s['rating']}）"
          else "#{s['nickname'] || '（ニックネーム未設定）'}（#{s['clue']}）"
          end
        end

        # The target's current state (it may have changed after the report).
        def current_target_state(report)
          case report.target_kind
          when "program"
            program = report.program
            program ? { label: program.status_label, program_id: program.id } : { label: "削除済み", program_id: nil }
          when "review"
            review = report.review
            review ? { label: review.status_label, review_id: review.id } : { label: "削除済み", review_id: nil }
          else
            { label: report.reported_user.suspended? ? "アカウント停止中" : "利用中", user_id: report.reported_user_id }
          end
        end

        def detail_json(report)
          summary_json(report).merge(
            detail: report.detail,
            source_url: report.source_url,
            snapshot: report.snapshot,
            current_state: current_target_state(report),
            program_id: report.program_id,
            review_id: report.review_id,
            other_reports: {
              total: Report.where(target_key: report.target_key).where.not(id: report.id).count,
              active: Report.active.where(target_key: report.target_key).where.not(id: report.id).count
            },
            next_statuses: Report::TRANSITIONS.fetch(report.status, []),
            history: report.events.map do |e|
              { from: e.from_status, to: e.to_status, note: e.note, admin: e.admin_user.name, created_at: e.created_at.iso8601 }
            end,
            personal_info_visible: current_admin.personal_info_access?
          )
        end
    end
  end
end
