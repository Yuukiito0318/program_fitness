# POST /api/my/inquiries/:inquiry_id/messages  自分の問い合わせに追加返信 { body }
# Policy 4: a follow-up on a resolved inquiry sets it back to "未対応".
# Only the user's own inquiries (current_user.inquiries) can be found; others are 404.
module Api
  module My
    class InquiryMessagesController < ApplicationController
      rate_limit to: 5, within: 1.hour, only: :create, with: -> { render_rate_limited }

      def create
        inquiry = current_user.inquiries.find_by(id: params[:inquiry_id])
        return render json: { error: "お問い合わせが見つかりません。" }, status: :not_found unless inquiry

        message = InquiryMessage.new(inquiry: inquiry, sender_type: "user", body: params[:body].to_s)
        unless message.valid?
          return render json: { errors: { "body" => message.errors.full_messages_for(:body) } }, status: :unprocessable_content
        end

        reopened = inquiry.resolved?
        inquiry.add_user_message!(params[:body].to_s)
        render json: {
          message: reopened ? "追加の返信を送信しました。対応状況は「未対応」に戻りました。" : "追加の返信を送信しました。"
        }, status: :created
      end
    end
  end
end
