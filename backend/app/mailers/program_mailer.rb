# Emails to sellers about their programs (運営停止・解除, M7). Sent through the configured delivery (SMTP when set
# in backend/.env, otherwise saved to tmp/mails in development).
#
# Contents: program title, the suspension reason (on suspension), and a link to "マイプログラム".
# Never any buyer information (no buyer names, emails, order numbers) or the operator's name.
class ProgramMailer < ApplicationMailer
  # A sending failure (e.g. SMTP down) must not affect the saved status change: log it and stop.
  rescue_from StandardError do |e|
    Rails.logger.error("[mail] program email failed: #{e.class}: #{e.message}")
  end

  # 運営停止のお知らせ
  def admin_suspended(program, event)
    @program = program
    @reason = event.reason
    @suspended_at = event.created_at
    @url = frontend_url("/my/programs/#{program.id}")
    @contact_url = frontend_url("/inquiries/new")
    mail subject: "【program fitness】プログラムの公開を停止しました（#{program.title}）", to: program.user.email_address
  end

  # 運営停止の解除のお知らせ
  def admin_unsuspended(program)
    @program = program
    @url = frontend_url("/my/programs/#{program.id}")
    mail subject: "【program fitness】プログラムの公開停止を解除しました（#{program.title}）", to: program.user.email_address
  end
end
