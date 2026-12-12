# 退会（本人, W2-W7）
#
# GET  /api/my/withdrawal  退会の画面用：退会できるか（できない理由, W3）、販売停止になるプログラム（W4）、保存期間（W7）
# POST /api/my/withdrawal  退会する { password }
#
# The password is asked again before withdrawing (assumption: an irreversible action, like the password change).
# Withdrawal itself is UserWithdrawal (shared with the operator's withdrawal). After it every session is deleted,
# so this request's session cookie is removed as well and the user is logged out.
# No refund or refund request is created. A completion email is sent (F3); a mail failure never undoes the withdrawal.
module Api
  module My
    class WithdrawalsController < ApplicationController
      include SafeMailDelivery

      rate_limit to: 10, within: 15.minutes, only: :create, with: -> { render_rate_limited }

      def show
        withdrawal = UserWithdrawal.new(current_user)
        render json: {
          can_withdraw: withdrawal.blockers.empty?,
          blockers: withdrawal.blockers,
          programs_to_suspend: withdrawal.programs_to_suspend.map { |p| { id: p.id, title: p.title } },
          # 4-4: programs under the operator's 非公開・販売停止・公開終了 stay as they are
          admin_suspended_programs_count: current_user.programs.where(status: Program::ADMIN_LOCKED_STATUSES).count,
          training_logs_count: current_user.training_logs.count,
          retention: retention_json
        }
      end

      def create
        user = current_user
        unless user.authenticate(params[:password].to_s)
          return render json: { errors: { "password" => [ "パスワードが正しくありません" ] } }, status: :unprocessable_content
        end

        # The address is read before the withdrawal (it is kept during the retention period anyway).
        email = user.email_address
        suspended = UserWithdrawal.new(user).call!(kind: "self")
        terminate_session
        # F3: completion email. A mail problem never undoes the withdrawal (SafeMailDelivery only logs it).
        deliver_mail_safely("account withdrawn (self) notice to user ##{user.id}") do
          AccountMailer.account_withdrawn(user.reload, email)
        end
        render json: { message: "退会しました。ご利用ありがとうございました。", suspended_programs: suspended,
                       retention: retention_json }
      rescue UserWithdrawal::NotAllowed => e
        render json: { error: e.message, code: "withdrawal_not_allowed" }, status: :conflict
      end

      private
        # The retention period (W7) as shown on the screen, from the single setting.
        def retention_json
          period = User.withdrawn_retention_period
          { days: (period / 1.day).round, label: period_label(period) }
        end

        def period_label(period)
          parts = period.parts
          return "#{parts[:years]}年" if parts.keys == [ :years ]
          return "#{parts[:months]}か月" if parts.keys == [ :months ]

          "#{(period / 1.day).round}日"
        end
    end
  end
end
