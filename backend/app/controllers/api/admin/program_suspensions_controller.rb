# POST   /api/admin/programs/:program_id/suspension  非公開・販売停止・公開終了 { kind: hide | stop | end, reason }
#                                                    （販売中・販売停止中 → 各区分。kind を省略すると stop＝販売停止）
# DELETE /api/admin/programs/:program_id/suspension  解除 { reason }（非公開・販売停止 → 販売停止中。公開終了は解除できない）
#
# M1-M8 and 4-4: every enabled operator may do this; the reason is required; the change is recorded in
# program_status_events and admin_audit_logs; the seller is notified on the screen and by email (a mail failure never
# undoes the change). No refund is made and no refund request is created (M4).
module Api
  module Admin
    class ProgramSuspensionsController < BaseController
      include SafeMailDelivery

      AUDIT_ACTIONS = { "hide" => "admin_hide_program", "stop" => "admin_suspend_program", "end" => "admin_end_program" }.freeze

      before_action :set_program

      def create
        kind = params[:kind].presence || "stop"
        event = @program.admin_restrict!(admin: current_admin, kind: kind, reason: params[:reason].to_s)
        label = @program.admin_restriction[:label]
        audit!(AUDIT_ACTIONS.fetch(kind), @program, { reason: event.reason, from: event.from_status, kind: kind })
        Notifier.program_admin_restricted(@program) # 通知（N1）: the seller (the reason is on the preview screen)
        queued = deliver_mail_safely("program admin #{kind} ##{@program.id}") { ProgramMailer.admin_suspended(@program, event) }
        render json: { message: "#{label}にしました。#{queued ? '販売者にメールで通知します。' : '（販売者へのメール通知は送信できませんでした）'}" },
               status: :created
      rescue Program::ReasonInvalid => e
        render json: { errors: e.errors }, status: :unprocessable_content
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      def destroy
        from = @program.admin_restriction&.dig(:label)
        event = @program.admin_unsuspend!(admin: current_admin, reason: params[:reason].to_s)
        audit!("admin_unsuspend_program", @program, { reason: event.reason, from: event.from_status })
        Notifier.program_admin_unsuspended(@program) # 通知（N1）
        queued = deliver_mail_safely("program admin unsuspension ##{@program.id}") { ProgramMailer.admin_unsuspended(@program, from) }
        render json: { message: "#{from}を解除しました（販売停止中に戻りました）。#{queued ? '販売者にメールで通知します。' : '（販売者へのメール通知は送信できませんでした）'}" }
      rescue Program::ReasonInvalid => e
        render json: { errors: e.errors }, status: :unprocessable_content
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      private
        def set_program
          @program = Program.includes(:user).find_by(id: params[:program_id])
          render json: { error: "プログラムが見つかりません。" }, status: :not_found unless @program
        end
    end
  end
end
