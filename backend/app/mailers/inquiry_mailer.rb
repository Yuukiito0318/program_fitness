# Emails about inquiries. Sent only through the configured delivery (iCloud SMTP when set in backend/.env,
# otherwise saved to tmp/mails in development).
#
# - Internal notes and operator names are never passed to these templates.
# - Message bodies are plain text and are escaped in the HTML templates (ERB <%= %>).
# - Guest (no-login) acknowledgements do NOT repeat the inquiry text: the form can be filled with any
#   address, so the email must not be usable to send arbitrary content to someone else.
class InquiryMailer < ApplicationMailer
  REPLY_GUIDE = "回答は3営業日以内を目安にしています（内容によってはお時間をいただく場合があります）。".freeze

  # A sending failure (e.g. SMTP down) must not affect the saved records: log it and stop.
  rescue_from StandardError do |e|
    Rails.logger.error("[mail] inquiry email failed: #{e.class}: #{e.message}")
  end

  # 問い合わせ受付の連絡
  def received(inquiry)
    @inquiry = inquiry
    @guest = inquiry.guest?
    @body = inquiry.first_message&.body unless @guest
    @url = frontend_url("/inquiries/#{inquiry.id}") unless @guest
    @reply_guide = REPLY_GUIDE
    mail subject: "【program fitness】お問い合わせを受け付けました（No.#{inquiry.id}）", to: inquiry.recipient_email
  end

  # 運営からの返信
  def replied(message)
    @inquiry = message.inquiry
    @reply = message.body
    @guest = @inquiry.guest?
    @url = @guest ? frontend_url("/contact") : frontend_url("/inquiries/#{@inquiry.id}")
    mail subject: "【program fitness】お問い合わせへの返信（No.#{@inquiry.id}）", to: @inquiry.recipient_email
  end

  # 回答予定日の設定・変更のお知らせ（policy 7）
  def expected_reply_date(inquiry)
    @inquiry = inquiry
    @date = inquiry.expected_reply_on
    @guest = inquiry.guest?
    @url = frontend_url("/inquiries/#{inquiry.id}") unless @guest
    mail subject: "【program fitness】お問い合わせの回答予定日のお知らせ（No.#{inquiry.id}）", to: inquiry.recipient_email
  end
end
