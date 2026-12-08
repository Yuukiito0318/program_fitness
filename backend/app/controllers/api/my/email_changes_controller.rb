# POST /api/my/email_change  メールアドレスの変更を申請（1-1） { current_password, email_address }
#
# The current password is checked. The new address must not be used by anyone (withdrawn users within the retention
# period included): same error as the sign-up form. A confirmation link is sent to the NEW address; nothing changes
# until it is opened (Api::EmailChangeConfirmationsController). A new request invalidates the previous link.
module Api
  module My
    class EmailChangesController < ApplicationController
      include UserJson
      include SafeMailDelivery

      rate_limit to: 5, within: 15.minutes, only: :create, with: -> { render_rate_limited }

      def create
        user = current_user
        unless user.authenticate(params[:current_password].to_s)
          return render json: { errors: { "current_password" => [ "現在のパスワードが正しくありません" ] } }, status: :unprocessable_content
        end

        new_email = params[:email_address].to_s.strip.downcase
        error = email_error(user, new_email)
        return render json: { errors: { "email_address" => [ error ] } }, status: :unprocessable_content if error

        user.update_columns(unconfirmed_email: new_email, email_change_sent_at: Time.current, updated_at: Time.current)
        deliver_mail_safely("email change confirmation to user ##{user.id}") { AccountMailer.email_change_confirmation(user) }
        render json: { message: "新しいメールアドレスに確認のメールを送りました。メールのリンクを開くと変更が完了します（それまでは今のアドレスのままです）。",
                       user: user_json(user) }
      end

      private
        # The same messages as the sign-up form (User validations), so nobody learns whether an address belongs to a
        # withdrawn account.
        def email_error(user, new_email)
          return "新しいメールアドレスを入力してください" if new_email.empty?
          return "今と同じメールアドレスです" if new_email == user.email_address

          probe = User.new(email_address: new_email)
          probe.validate
          probe.errors.full_messages_for(:email_address).first
        end
    end
  end
end
