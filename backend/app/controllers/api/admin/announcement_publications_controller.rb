# POST /api/admin/announcements/:announcement_id/publication  お知らせの配信（N5）
# The announcement appears in every user's notification list, including users who register later (N8).
# Already published → 409. Recorded in the operator audit log.
module Api
  module Admin
    class AnnouncementPublicationsController < BaseController
      def create
        announcement = Announcement.find_by(id: params[:announcement_id])
        return render json: { error: "お知らせが見つかりません。" }, status: :not_found unless announcement

        announcement.publish!(current_admin)
        audit!("publish_announcement", announcement, { title: announcement.title })
        render json: { message: "配信しました。利用者全員の通知に表示されます。" }, status: :created
      rescue Announcement::AlreadyPublished => e
        render json: { error: e.message }, status: :conflict
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end
    end
  end
end
