# POST /api/admin/users/:user_id/withdrawal  運営の退会処理（W10） { reason }
#
# Same permission as suspension (user_management_access, checked on the server). The reason is required, recorded
# on the user and in the operator audit log, and sent to the user by email (like a suspension).
# The withdrawal itself is UserWithdrawal, shared with the user's own withdrawal (W3-W9): refused while a refund
# request the user is part of is under review. No refund or refund request is created.
module Api
  module Admin
    class WithdrawalsController < BaseController
      include SafeMailDelivery

      before_action :require_user_management_access!
      before_action :set_user

      def create
        reason = params[:reason].to_s.strip
        if reason.empty?
          return render json: { errors: { "reason" => [ "退会処理の理由を入力してください" ] } }, status: :unprocessable_content
        end
        if reason.length > UserWithdrawal::REASON_MAX_LENGTH
          return render json: { errors: { "reason" => [ "退会処理の理由は#{UserWithdrawal::REASON_MAX_LENGTH}文字以内で入力してください" ] } },
                        status: :unprocessable_content
        end

        # The address is read before the withdrawal (it is kept during the retention period anyway).
        email = @user.email_address
        suspended = nil
        ActiveRecord::Base.transaction do
          suspended = UserWithdrawal.new(@user).call!(kind: "admin", admin: current_admin, reason: reason)
          audit!("withdraw_user", @user, { reason: reason, suspended_programs: suspended })
        end
        mailed = deliver_mail_safely("account withdrawn notice to user ##{@user.id}") do
          AccountMailer.account_withdrawn_by_admin(@user.reload, reason, email)
        end

        message = "退会処理を行いました。"
        message += "販売中だったプログラム #{suspended.size}件を販売停止にしました。" if suspended.any?
        message += mailed ? "本人に通知メールを送信します。" : "通知メールの送信を開始できませんでした（処理は完了しています）。"
        render json: { message: message, suspended_programs: suspended }, status: :created
      rescue UserWithdrawal::NotAllowed => e
        render json: { error: e.message, code: "withdrawal_not_allowed" }, status: :conflict
      end

      private
        def set_user
          @user = User.find_by(id: params[:user_id])
          render json: { error: "ユーザーが見つかりません。" }, status: :not_found unless @user
        end
    end
  end
end
