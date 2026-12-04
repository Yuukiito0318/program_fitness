# POST /api/admin/inquiries/:inquiry_id/replies  運営から返信 { body, status? }
# Saves the reply (and optional status change) first, then emails the user. Internal notes are never emailed.
module Api
  module Admin
    class InquiryRepliesController < BaseController
      include SafeMailDelivery

      before_action :require_inquiry_management_access!
      before_action :set_inquiry

      def create
        if params[:status].present? && !Inquiry.statuses.key?(params[:status])
          return render json: { errors: { "status" => [ "対応状況が正しくありません" ] } }, status: :unprocessable_content
        end

        message = @inquiry.messages.build(sender_type: "admin", admin_user: current_admin, body: params[:body].to_s)
        unless message.valid?
          return render json: { errors: { "body" => message.errors.full_messages_for(:body) } }, status: :unprocessable_content
        end

        Inquiry.transaction do
          message.save!
          @inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "replied",
                                  data: { message_id: message.id })
          before_status = @inquiry.status
          @inquiry.update!(last_message_at: message.created_at, status: params[:status].presence || @inquiry.status)
          if before_status != @inquiry.status
            @inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "status_changed",
                                    data: { from: before_status, to: @inquiry.status })
          end
          audit!("reply_inquiry", @inquiry, { message_id: message.id, status: @inquiry.status })
        end
        mail_queued = deliver_mail_safely("inquiry reply ##{message.id}") { InquiryMailer.replied(message) }
        Notifier.inquiry_replied(@inquiry) # 通知（N1）: logged-in inquiries only

        render json: { message: mail_queued ? "返信しました。利用者にメールで通知します。" : "返信しました（メール通知は送信できませんでした）。" },
               status: :created
      end

      private
        def set_inquiry
          @inquiry = Inquiry.find_by(id: params[:inquiry_id])
          render json: { error: "お問い合わせが見つかりません。" }, status: :not_found unless @inquiry
        end
    end
  end
end
