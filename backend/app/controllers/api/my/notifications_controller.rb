# 通知（利用者, N3-N4, N8）. Only the logged-in user's own notifications (others are 404).
#
# GET    /api/my/notifications               一覧（出来事の通知と運営からのお知らせを新しい順に混ぜて20件ずつ）
# GET    /api/my/notifications/unread_count  未読の件数
# POST   /api/my/notifications/read_all      すべて既読（出来事の通知とお知らせの両方）
# POST   /api/my/notifications/:id/read      1件の既読
# DELETE /api/my/notifications/:id           1件の削除（自分の一覧から消える）
#
# Announcements are read / hidden through /api/my/announcements/:id.
module Api
  module My
    class NotificationsController < ApplicationController
      include NotificationJson

      before_action :set_notification, only: %i[read destroy]

      def index
        feed = NotificationFeed.new(current_user)
        page = [ params[:page].to_i, 1 ].max
        items = feed.page(page)
        total = feed.total
        render json: {
          items: items.map { |item| item.is_a?(Notification) ? notification_json(item) : announcement_item_json(item, feed) },
          unread_count: feed.unread_count,
          total: total, page: page, per_page: NotificationFeed::PER_PAGE,
          total_pages: (total.to_f / NotificationFeed::PER_PAGE).ceil
        }
      end

      def unread_count
        render json: { unread_count: NotificationFeed.new(current_user).unread_count }
      end

      def read
        @notification.update!(read_at: Time.current) unless @notification.read_at
        render json: { notification: notification_json(@notification), unread_count: NotificationFeed.new(current_user).unread_count }
      end

      def read_all
        now = Time.current
        current_user.notifications.shown.unread.update_all(read_at: now, updated_at: now)
        NotificationFeed.new(current_user).visible_announcements.find_each do |announcement|
          receipt = AnnouncementReceipt.for(current_user, announcement)
          receipt.update!(read_at: now) unless receipt.read_at
        end
        render json: { message: "すべて既読にしました。", unread_count: 0 }
      end

      def destroy
        @notification.update!(deleted_at: Time.current)
        render json: { message: "通知を削除しました。", unread_count: NotificationFeed.new(current_user).unread_count }
      end

      private
        def set_notification
          @notification = current_user.notifications.shown.find_by(id: params[:id])
          render json: { error: "通知が見つかりません。" }, status: :not_found unless @notification
        end
    end
  end
end
