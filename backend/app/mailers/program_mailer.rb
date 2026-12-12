# Emails to sellers about their programs (運営の非公開・販売停止・公開終了と解除, M7, 4-4). Sent through the configured
# delivery (SMTP when set in backend/.env, otherwise saved to tmp/mails in development).
#
# Contents: program title, which restriction and what it means, the reason, and a link to "マイプログラム".
# Never any buyer information (no buyer names, emails, order numbers) or the operator's name.
class ProgramMailer < ApplicationMailer
  # A sending failure (e.g. SMTP down) must not affect the saved status change: log it and stop.
  rescue_from StandardError do |e|
    Rails.logger.error("[mail] program email failed: #{e.class}: #{e.message}")
  end

  # 非公開・販売停止・公開終了のお知らせ (the kind comes from the event's new status)
  def admin_suspended(program, event)
    @program = program
    @restriction = Program::ADMIN_RESTRICTIONS.values.find { |r| r[:status] == event.to_status } ||
                   Program::ADMIN_RESTRICTIONS["stop"]
    @reason = event.reason
    @suspended_at = event.created_at
    @url = frontend_url("/my/programs/#{program.id}")
    @contact_url = frontend_url("/inquiries/new")
    mail subject: "【program fitness】プログラムを#{@restriction[:label]}にしました（#{program.title}）", to: program.user.email_address
  end

  # 解除のお知らせ（非公開・販売停止 → 販売停止中）
  def admin_unsuspended(program, from_label = "販売停止")
    @program = program
    @from_label = from_label
    @url = frontend_url("/my/programs/#{program.id}")
    mail subject: "【program fitness】プログラムの#{from_label}を解除しました（#{program.title}）", to: program.user.email_address
  end
end
