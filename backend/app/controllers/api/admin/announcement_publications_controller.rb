# POST   /api/admin/announcements/:announcement_id/publication  お知らせの配信（N5）
# DELETE /api/admin/announcements/:announcement_id/publication  配信取り消し { reason }（P7）
#
# Publishing shows it in the notification list of every user in its audience within its period (4-5), including users
# who register later (N8). Retracting removes
# it from every list and unread count; operators still see it as 取り消し済み with who / when / why. Every enabled
# operator may do both (N6). Recorded in the operator audit log.
module Api
  module Admin
    class AnnouncementPublicationsController < BaseController
      before_action :set_announcement

      def create
        @announcement.publish!(current_admin)
        audit!("publish_announcement", @announcement, { title: @announcement.title })
        render json: { message: publish_message }, status: :created
      rescue Announcement::AlreadyPublished, Announcement::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end

      def destroy
        @announcement.retract!(admin: current_admin, reason: params[:reason])
        audit!("retract_announcement", @announcement, { title: @announcement.title, reason: @announcement.retraction_reason })
        render json: { message: "配信を取り消しました。利用者の通知一覧から消えました。" }
      rescue Announcement::InvalidTransition => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        errors = e.record.errors.to_hash(true)
        errors["reason"] = errors.delete(:retraction_reason) if errors.key?(:retraction_reason)
        render json: { errors: errors }, status: :unprocessable_content
      end

      private
        # 4-5: the target and the period are judged when the list is shown (a scheduled one appears by itself).
        def publish_message
          a = @announcement
          target = a.audience == "all" ? "利用者全員" : "「#{a.audience_label}」"
          period = a.ends_at ? "#{I18n.l(a.ends_at, format: :long)}まで" : ""
          if a.delivery_status == "scheduled"
            "配信を予約しました。#{I18n.l(a.starts_at, format: :long)}から#{period}#{target}の通知に表示されます。"
          elsif a.delivery_status == "ended"
            "配信しましたが、配信終了日時を過ぎているため利用者には表示されません。"
          else
            "配信しました。#{period.empty? ? '' : "#{period}、"}#{target}の通知に表示されます。"
          end
        end

        def set_announcement
          @announcement = Announcement.find_by(id: params[:announcement_id])
          render json: { error: "お知らせが見つかりません。" }, status: :not_found unless @announcement
        end
    end
  end
end
