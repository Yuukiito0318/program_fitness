# Emails to operators.
class AdminMailer < ApplicationMailer
  # A sending failure must not affect the saved invitation: log it and stop (the invitation can be re-sent).
  rescue_from StandardError do |e|
    Rails.logger.error("[mail] operator email failed: #{e.class}: #{e.message}")
  end

  # 運営者の招待（A2）: only the password-setting link and its expiry. No permission list (assumption: kept out of the
  # email on purpose) and never a password. The token is made here, when the email is built, from the current
  # invitation time — a re-sent invitation makes this link invalid.
  def invitation(admin)
    @admin = admin
    @url = frontend_url("/admin/set-password", token: admin.generate_token_for(:invitation))
    @expires_at = admin.invitation_sent_at + AdminUser::INVITATION_EXPIRES_IN
    @expires_in_hours = (AdminUser::INVITATION_EXPIRES_IN / 1.hour).to_i
    mail subject: "【program fitness 運営】運営画面へのご招待（パスワードの設定）", to: admin.email_address
  end

  # パスワード再設定（P2）: sent by an operator manager. Only the link and its expiry (same as the invitation).
  def password_reset(admin)
    @admin = admin
    @url = frontend_url("/admin/reset-password", token: admin.generate_token_for(:password_reset))
    @expires_at = admin.password_reset_sent_at + AdminUser::INVITATION_EXPIRES_IN
    @expires_in_hours = (AdminUser::INVITATION_EXPIRES_IN / 1.hour).to_i
    mail subject: "【program fitness 運営】パスワード再設定のご案内", to: admin.email_address
  end
end
