# POST   /api/admin/programs/:program_id/suspension  運営停止 { reason }（販売中・販売停止中 → 運営停止中）
# DELETE /api/admin/programs/:program_id/suspension  解除     { reason }（運営停止中 → 販売停止中）
#
# M1-M8: every enabled operator may do this; the reason is required; the change is recorded in
# program_status_events and admin_audit_logs; the seller is notified by email (a mail failure never undoes
# the change). No refund is made and no refund request is created (M4).
module Api
  module Admin
    class ProgramSuspensionsController < BaseController
      include SafeMailDelivery

      before_action :set_program

      def create
        event = @program.admin_suspend!(admin: current_admin, reason: params[:reason].to_s)
        audit!("admin_suspend_program", @program, { reason: event.reason, from: event.from_status })
        Notifier.program_admin_suspended(@program) # 通知（N1）: the seller (the reason is on the preview screen)
        queued = deliver_mail_safely("program admin suspension ##{@program.id}") { ProgramMailer.admin_suspended(@program, event) }
        render json: { message: "運営停止にしました。#{queued ? '販売者にメールで通知します。' : '（販売者へのメール通知は送信できませんでした）'}" },
               status: :created
      rescue Program::ReasonInvalid => e
        render json: { errors: e.errors }, status: :unprocessable_content
      rescue Program::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      end

      def destroy
        event = @program.admin_unsuspend!(admin: current_admin, reason: params[:reason].to_s)
        audit!("admin_unsuspend_program", @program, { reason: event.reason })
        Notifier.program_admin_unsuspended(@program) # 通知（N1）
        queued = deliver_mail_safely("program admin unsuspension ##{@program.id}") { ProgramMailer.admin_unsuspended(@program) }
        render json: { message: "運営停止を解除しました（販売停止中に戻りました）。#{queued ? '販売者にメールで通知します。' : '（販売者へのメール通知は送信できませんでした）'}" }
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
