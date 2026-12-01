# The logged-in user's reports (通報).
#
# POST /api/my/reports  通報する { report: { target_kind, program_id?, review_id?, context?, reason_category, detail, source_url? } }
#   - program: target_kind=program, program_id
#   - review:  target_kind=review,  review_id
#   - user:    target_kind=user, context=program_seller + program_id, or context=review_author + review_id
#     (R5: the reported user is decided on the server; no user id is sent or shown)
# GET  /api/my/reports  自分の通報の一覧（R7: 状況の表示だけ。運営のメモや対応の中身は返さない）
#
# Reporting never changes the target. The reported user is never told who reported.
module Api
  module My
    class ReportsController < ApplicationController
      ALREADY_REPORTED = "この内容はすでに通報済みで、運営が確認しています。".freeze

      def index
        reports = current_user.reports.order(created_at: :desc, id: :desc)
        render json: { reports: reports.map { |r| reporter_json(r) } }
      end

      def create
        attrs = params.expect(report: %i[target_kind program_id review_id context reason_category detail source_url])
        report = Report.build_for(current_user, attrs)
        report.assign_attributes(attrs.slice(:reason_category, :detail, :source_url))
        if Report.active.exists?(reporter_id: current_user.id, target_key: report.target_key)
          return render json: { error: ALREADY_REPORTED, code: "already_reported" }, status: :conflict
        end

        if report.save
          render json: { message: "通報を受け付けました。運営が確認します。", report: reporter_json(report) }, status: :created
        else
          render json: { errors: report.errors.to_hash(true) }, status: :unprocessable_content
        end
      rescue Report::NotReportable => e
        render json: { error: e.message, code: "not_reportable" }, status: e.status
      rescue ActiveRecord::RecordNotUnique
        render json: { error: ALREADY_REPORTED, code: "already_reported" }, status: :conflict
      end

      private
        # R7: only "受付済み / 対応中 / 対応を終えました". The internal status (resolved vs no_action) is not returned.
        def reporter_json(report)
          {
            id: report.id,
            target_kind: report.target_kind,
            target_kind_label: Report::TARGET_KINDS[report.target_kind],
            target_label: target_label(report),
            reason_label: report.reason_label,
            created_at: report.created_at.iso8601,
            status_label: report.reporter_status_label
          }
        end

        def target_label(report)
          s = report.snapshot
          case report.target_kind
          when "program" then s["title"]
          when "review" then "「#{s['program_title']}」へのレビュー"
          else s["clue"]
          end
        end
    end
  end
end
