# POST /api/email_change_confirmation  { token }  メールアドレスの変更の確定（1-1）。ログインしていなくても開ける。
#
# The link was sent to the new address; opening it switches the address (and marks it verified). The old address is
# told about the change (with a contact for people who did not make it). Like a password change, every other login
# session of the user is logged out; the session of this browser, if it is the same user's, stays.
# Invalid: expired (24 hours), replaced by a newer request, already used, withdrawn user, or the new address has been
# taken by someone else in the meantime.
module Api
  class EmailChangeConfirmationsController < ApplicationController
    include SafeMailDelivery

    allow_unauthenticated_access
    rate_limit to: 10, within: 10.minutes, with: -> { render_rate_limited }

    INVALID_LINK = "確認リンクが無効か、有効期限が切れています。マイページからもう一度変更を申請してください。".freeze

    def create
      user = User.find_by_token_for(:email_change, params[:token].to_s)
      user = nil if user&.withdrawn? || user&.unconfirmed_email.blank?
      return render json: { error: INVALID_LINK }, status: :unprocessable_content unless user

      old_email = user.email_address
      if User.where(email_address: user.unconfirmed_email).where.not(id: user.id).exists?
        return render json: { error: "このメールアドレスは使用できません。別のアドレスで申請してください。" }, status: :unprocessable_content
      end

      keep = authenticated? && Current.session.user_id == user.id ? Current.session.id : nil
      User.transaction do
        user.update!(email_address: user.unconfirmed_email, email_verified_at: Time.current,
                     unconfirmed_email: nil, email_change_sent_at: nil)
        user.sessions.where.not(id: keep).delete_all
      end
      deliver_mail_safely("email changed notice to user ##{user.id}") { AccountMailer.email_changed(user, old_email) }
      render json: { message: "メールアドレスを変更しました。" }
    end
  end
end
