# 運営からのお知らせ（利用者, N4-N8）. Published announcements for this user within their period only (4-5; others are 404). The read / hidden state is the
# user's own (AnnouncementReceipt) and never affects other users.
#
# GET    /api/my/announcements/:id       本文を全部表示（開いたら既読）
# POST   /api/my/announcements/:id/read  既読
# DELETE /api/my/announcements/:id       自分の一覧から削除（非表示）
module Api
  module My
    class AnnouncementsController < ApplicationController
      include NotificationJson

      before_action :set_announcement

      def show
        receipt = AnnouncementReceipt.for(current_user, @announcement)
        return render json: { error: "お知らせが見つかりません。" }, status: :not_found if receipt.deleted_at

        receipt.update!(read_at: Time.current) unless receipt.read_at
        render json: { announcement: announcement_detail_json(@announcement),
                       unread_count: NotificationFeed.new(current_user).unread_count }
      end

      def read
        receipt = AnnouncementReceipt.for(current_user, @announcement)
        receipt.update!(read_at: Time.current) unless receipt.read_at
        render json: { unread_count: NotificationFeed.new(current_user).unread_count }
      end

      def destroy
        receipt = AnnouncementReceipt.for(current_user, @announcement)
        receipt.update!(deleted_at: Time.current) unless receipt.deleted_at
        render json: { message: "お知らせを一覧から削除しました。", unread_count: NotificationFeed.new(current_user).unread_count }
      end

      private
        def set_announcement
          @announcement = Announcement.visible_to(current_user).find_by(id: params[:id])
          render json: { error: "お知らせが見つかりません。" }, status: :not_found unless @announcement
        end
    end
  end
end
