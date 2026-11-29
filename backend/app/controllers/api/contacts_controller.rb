# POST /api/contact  ログイン不要のお問い合わせ窓口（policy 8: アカウント停止中などでログインできない人向け）
#   { contact: { contact_email, contact_name?, category, subject, body } }
#
# The response is ALWAYS the same for a valid submission, whether or not the email belongs to an account
# and whether that account is suspended, so a third party cannot learn anything about accounts.
# The acknowledgement email contains only the reception number (not the text), so the form cannot be
# used to send arbitrary content to someone else's address.
module Api
  class ContactsController < ApplicationController
    include SafeMailDelivery

    allow_unauthenticated_access
    # Policy 9: 1時間に5件
    rate_limit to: 5, within: 1.hour, only: :create, with: -> { render_rate_limited }

    def create
      attrs = params.expect(contact: [ :contact_email, :contact_name, :category, :subject, :body ])
      inquiry = Inquiry.new(source: :guest, contact_email: attrs[:contact_email].to_s, contact_name: attrs[:contact_name].to_s,
                            category: attrs[:category], subject: attrs[:subject].to_s, last_message_at: Time.current)
      message = InquiryMessage.new(sender_type: "user", body: attrs[:body].to_s)
      inquiry.valid?
      message.valid?
      errors = inquiry.errors.to_hash(true).slice(:contact_email, :contact_name, :category, :subject)
      errors[:body] = message.errors.full_messages_for(:body) if message.errors[:body].any?
      return render json: { errors: errors }, status: :unprocessable_content if errors.any?

      inquiry = Inquiry.submit_as_guest!(contact_email: attrs[:contact_email], contact_name: attrs[:contact_name],
                                         category: attrs[:category], subject: attrs[:subject], body: attrs[:body])
      deliver_mail_safely("guest inquiry received ##{inquiry.id}") { InquiryMailer.received(inquiry) }

      render json: {
        message: "お問い合わせを受け付けました。入力いただいたメールアドレス宛に受付番号をお送りします。" \
                 "回答は3営業日以内を目安にしています。",
        reception_number: inquiry.id
      }, status: :created
    end
  end
end
