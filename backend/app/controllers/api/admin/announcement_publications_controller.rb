# POST   /api/admin/announcements/:announcement_id/publication  お知らせの配信（N5）
# DELETE /api/admin/announcements/:announcement_id/publication  配信取り消し { reason }（P7）
#
# Publishing shows it in every user's notification list, including users who register later (N8). Retracting removes
# it from every list and unread count; operators still see it as 取り消し済み with who / when / why. Every enabled
# operator may do both (N6). Recorded in the operator audit log.
module Api
  module Admin
    class AnnouncementPublicationsController < BaseController
      before_action :set_announcement

      def create
        @announcement.publish!(current_admin)
        audit!("publish_announcement", @announcement, { title: @announcement.title })
        render json: { message: "配信しました。利用者全員の通知に表示されます。" }, status: :created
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
        def set_announcement
          @announcement = Announcement.find_by(id: params[:announcement_id])
          render json: { error: "お知らせが見つかりません。" }, status: :not_found unless @announcement
        end
    end
  end
end
