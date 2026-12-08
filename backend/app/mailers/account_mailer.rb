class AccountMailer < ApplicationMailer
  # 新規登録時・再送時：メールアドレス確認
  def email_verification(user)
    @user = user
    @url = frontend_url("/verify-email", token: user.generate_token_for(:email_verification))
    @expires_in_hours = (User::EMAIL_VERIFICATION_EXPIRES_IN / 1.hour).to_i
    mail subject: "【program fitness】メールアドレスの確認", to: user.email_address
  end

  # パスワードを忘れた場合：再設定リンク
  def password_reset(user)
    @user = user
    @url = frontend_url("/reset-password", token: user.generate_token_for(:password_reset))
    @expires_in_minutes = (User::PASSWORD_RESET_EXPIRES_IN / 1.minute).to_i
    mail subject: "【program fitness】パスワード再設定のご案内", to: user.email_address
  end

  # ログイン中のパスワード変更：登録メールアドレスへ通知（仕様で確定）
  def password_changed(user)
    @user = user
    @changed_at = Time.current
    @forgot_url = frontend_url("/forgot-password")
    mail subject: "【program fitness】パスワードが変更されました", to: user.email_address
  end

  # 運営によるアカウント停止：本人へ通知
  # Policy: include the reason for the user (user_reason), the period, and the contact.
  # The operator-only internal_note is never passed to the template.
  def account_suspended(user, suspension)
    @user = user
    @user_reason = suspension.user_reason
    @starts_at = suspension.starts_at
    @ends_at = suspension.ends_at
    @support_contact = support_contact
    mail subject: "【program fitness】アカウントの利用停止のお知らせ", to: user.email_address
  end

  # 運営による停止解除：本人へ通知
  def account_reinstated(user)
    @user = user
    @login_url = frontend_url("/login")
    @support_contact = support_contact
    mail subject: "【program fitness】アカウントの利用停止解除のお知らせ", to: user.email_address
  end

  # メールアドレスの変更の確認（1-1）: sent to the NEW address; the change happens when the link is opened.
  def email_change_confirmation(user)
    @user = user
    @url = frontend_url("/confirm-email-change", token: user.generate_token_for(:email_change))
    @expires_in_hours = (User::EMAIL_VERIFICATION_EXPIRES_IN / 1.hour).to_i
    mail subject: "【program fitness】メールアドレス変更の確認", to: user.unconfirmed_email
  end

  # メールアドレスが変更されたお知らせ（1-1）: sent to the OLD address after the change.
  def email_changed(user, old_email)
    @user = user
    @changed_at = Time.current
    @support_contact = support_contact
    mail subject: "【program fitness】メールアドレスが変更されました", to: old_email
  end

  # 本人の退会の完了（F3）：完了したこと・退会日時・保存期間とその後の削除・心当たりがない場合の問い合わせ先。
  # email: the address at the time of the withdrawal (passed explicitly; the mail is sent in the background).
  def account_withdrawn(user, email)
    @user = user
    @withdrawn_at = user.withdrawn_at
    @retention_label = retention_label
    @support_contact = support_contact
    mail subject: "【program fitness】退会手続きが完了しました", to: email
  end

  # 運営による退会処理：本人へ通知（W10）。Like a suspension notice: the reason, what happens, and the contact.
  # email: the address at the time of the withdrawal (passed explicitly; the mail is sent in the background).
  def account_withdrawn_by_admin(user, reason, email)
    @user = user
    @reason = reason
    @withdrawn_at = user.withdrawn_at
    @retention_label = retention_label
    @support_contact = support_contact
    mail subject: "【program fitness】アカウントの退会処理のお知らせ", to: email
  end

  private
    def retention_label
      period = User.withdrawn_retention_period
      parts = period.parts
      return "#{parts[:years]}年" if parts.keys == [ :years ]
      return "#{parts[:months]}か月" if parts.keys == [ :months ]

      "#{(period / 1.day).round}日"
    end

    # Contact shown in account notices. SUPPORT_CONTACT (backend/.env) overrides it; otherwise the
    # no-login contact form, which suspended users can use (policy 8).
    def support_contact
      ENV["SUPPORT_CONTACT"].presence || "お問い合わせフォーム（ログイン不要）: #{frontend_url('/contact')}"
    end
end
