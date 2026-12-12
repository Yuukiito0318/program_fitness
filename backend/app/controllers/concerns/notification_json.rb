# JSON for the user's notification list. Only the text built by Notification (no params are returned as such), the
# link, and the read state: nothing about other people, operator notes or report outcomes (N2).
module NotificationJson
  extend ActiveSupport::Concern

  # In the list, an announcement's body is cut to this length (the detail screen shows all of it).
  ANNOUNCEMENT_EXCERPT_LENGTH = 80

  private
    def notification_json(notification)
      {
        key: "notification-#{notification.id}",
        type: "notification",
        id: notification.id,
        kind: notification.kind,
        category: notification.category,
        category_label: notification.category_label,
        title: notification.title,
        body: notification.body,
        link_path: notification.link_path,
        read: notification.read_at.present?,
        created_at: notification.created_at.iso8601
      }
    end

    def announcement_item_json(announcement, feed)
      body = announcement.body
      {
        key: "announcement-#{announcement.id}",
        type: "announcement",
        id: announcement.id,
        category: "announcement",
        category_label: "運営からのお知らせ",
        title: announcement.title,
        body: body.length > ANNOUNCEMENT_EXCERPT_LENGTH ? "#{body[0, ANNOUNCEMENT_EXCERPT_LENGTH]}…" : body,
        link_path: "/notifications/announcements/#{announcement.id}",
        read: feed.announcement_read?(announcement),
        created_at: announcement.delivered_at.iso8601,
        updated_at: announcement.content_updated_at&.iso8601
      }
    end

    def announcement_detail_json(announcement)
      {
        id: announcement.id,
        title: announcement.title,
        body: announcement.body,
        published_at: announcement.delivered_at.iso8601,
        updated_at: announcement.content_updated_at&.iso8601
      }
    end
end
