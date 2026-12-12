# Sale operations on the logged-in user's own program (販売開始の最終確認・販売停止・販売再開・下書きに戻す).
#
# GET  /api/my/programs/:program_id/sale                  販売開始・再開の条件と、満たしていない理由
# POST /api/my/programs/:program_id/sale { agreed: true, agreed_no_claims: true } 販売開始（下書き → 販売中。S3 の条件をすべて確認）
#      agreed_no_claims: ダイエット・健康のプログラムだけ必要（D8「効果を断定する表現を使っていません」）
# POST /api/my/programs/:program_id/sale/suspend          販売停止（販売中 → 販売停止中）
# POST /api/my/programs/:program_id/sale/resume           販売再開（販売停止中 → 販売中。販売者の条件を再確認）
# POST /api/my/programs/:program_id/sale/return_to_draft  下書きに戻す（購入者0人のときだけ）
#
# Only the owner's programs are found (404 otherwise). Every operation locks the program row and checks the
# current state (409 for an invalid transition, 422 with the failed checks when conditions are not met).
# No real sale, payment or identity verification service is involved.
module Api
  module My
    class ProgramSalesController < ApplicationController
      before_action :set_program

      def show
        render json: sale_json
      end

      def create
        agreed = ActiveModel::Type::Boolean.new.cast(params[:agreed]) == true
        agreed_no_claims = ActiveModel::Type::Boolean.new.cast(params[:agreed_no_claims]) == true
        @program.start_sale!(actor: current_user, agreed: agreed, agreed_no_claims: agreed_no_claims)
        render_done("販売を開始しました（デモ）。検索とプログラム詳細に表示されます。")
      rescue Program::SaleConditionsNotMet => e
        render json: { error: e.message, checks: e.checks }, status: :unprocessable_content
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      def suspend
        @program.suspend_sale!(actor: current_user)
        render_done("販売を停止しました。検索とプログラム詳細には表示されず、新しく購入できません。購入済みの方は引き続き閲覧できます。")
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      def resume
        @program.resume_sale!(actor: current_user)
        render_done("販売を再開しました。")
      rescue Program::SaleConditionsNotMet => e
        render json: { error: "販売者の条件を満たしていないため、販売を再開できません。", checks: e.checks }, status: :unprocessable_content
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      def return_to_draft
        @program.return_to_draft!(actor: current_user)
        render_done("下書きに戻しました。編集できます（販売するには、もう一度最終確認が必要です）。")
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      private
        def set_program
          @program = current_user.programs.includes(days: :exercises).find_by(id: params[:program_id])
          render json: { error: "プログラムが見つかりません。" }, status: :not_found unless @program
        end

        def render_done(message)
          render json: { message: message }.merge(sale_json)
        end

        def sale_json
          program = @program.reload
          start_checks = program.draft? ? program.sale_checks(current_user) : []
          resume_checks = program.suspended? ? program.sale_checks(current_user, include_program: false) : []
          {
            status: program.status,
            status_label: program.status_label,
            genre: program.genre,
            genre_label: program.genre_label,
            # D8: the extra agreement shown on the final confirmation (nil for 筋トレ)
            no_claims_agreement: program.wellness? ? Program::NO_CLAIMS_AGREEMENT : nil,
            buyers_count: program.buyers_count,
            start_checks: start_checks,
            can_start_sale: program.draft? && start_checks.all? { |c| c[:met] },
            resume_checks: resume_checks,
            can_resume: program.suspended? && resume_checks.all? { |c| c[:met] },
            # The operator's name is not shown to sellers; the reason of an operator suspension is (M7).
            history: program.status_events.map do |e|
              { from: e.from_status, to: e.to_status, actor_type: e.actor_type,
                reason: e.actor_type == "admin" ? e.reason : nil, created_at: e.created_at.iso8601 }
            end
          }
        end
    end
  end
end
