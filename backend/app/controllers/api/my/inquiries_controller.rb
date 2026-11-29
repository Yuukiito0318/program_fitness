# The logged-in user's own inquiries.
#
# GET  /api/my/inquiries      自分の問い合わせ一覧
# POST /api/my/inquiries      問い合わせを送信 { inquiry: { category, subject, body } }
# GET  /api/my/inquiries/:id  内容・送信日時・運営からの返信・対応状況
#
# Every query goes through current_user.inquiries, so another user's inquiry is 404.
# Never returned to users: internal notes, the assigned operator, operator names.
module Api
  module My
    class InquiriesController < ApplicationController
      include SafeMailDelivery

      rate_limit to: 5, within: 1.hour, only: :create, with: -> { render_rate_limited }

      def index
        inquiries = current_user.inquiries.order(created_at: :desc)
        render json: { inquiries: inquiries.map { |i| summary_json(i) } }
      end

      def show
        inquiry = current_user.inquiries.includes(:messages).find_by(id: params[:id])
        return render json: { error: "お問い合わせが見つかりません。" }, status: :not_found unless inquiry

        render json: { inquiry: detail_json(inquiry) }
      end

      def create
        attrs = params.expect(inquiry: [ :category, :subject, :body ])
        inquiry = Inquiry.new(user: current_user, category: attrs[:category], subject: attrs[:subject].to_s,
                              last_message_at: Time.current)
        message = InquiryMessage.new(sender_type: "user", body: attrs[:body].to_s)
        inquiry.valid?
        message.valid?
        errors = inquiry.errors.to_hash(true).except(:last_message_at)
        errors[:body] = message.errors.full_messages_for(:body) if message.errors[:body].any?
        return render json: { errors: errors }, status: :unprocessable_content if errors.any?

        inquiry = Inquiry.submit!(user: current_user, category: attrs[:category], subject: attrs[:subject], body: attrs[:body])
        # Saved first; a mail problem never loses the inquiry.
        deliver_mail_safely("inquiry received ##{inquiry.id}") { InquiryMailer.received(inquiry) }

        render json: { inquiry: detail_json(inquiry.reload) }, status: :created
      end

      private
        def summary_json(i)
          {
            id: i.id,
            category: i.category,
            subject: i.subject,
            status: i.status,
            created_at: i.created_at.iso8601,
            last_message_at: i.last_message_at.iso8601
          }
        end

        def detail_json(i)
          summary_json(i).merge(
            expected_reply_on: (i.in_progress? ? i.expected_reply_on&.iso8601 : nil),
            messages: i.messages.map do |m|
              # Replies are shown as from "運営" (operator names are not shown to users).
              { id: m.id, from: m.sender_type, body: m.body, created_at: m.created_at.iso8601 }
            end
          )
        end
    end
  end
end
