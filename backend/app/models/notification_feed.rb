# One user's notification list (N3, N4, N8): event notifications and published announcements, newest first, mixed and
# paged in the database (UNION ALL). Announcements are dated by their publish time, or by their start time when that is
# later (4-5; editing does not move them). Only announcements for this user within their period are included.
#
#   feed = NotificationFeed.new(user)
#   feed.page(1)        # => [Notification | Announcement, ...] (20 per page)
#   feed.total / feed.unread_count
class NotificationFeed
  PER_PAGE = 20

  attr_reader :user

  def initialize(user)
    @user = user
  end

  def page(number)
    offset = ([ number.to_i, 1 ].max - 1) * PER_PAGE
    rows = ActiveRecord::Base.connection.select_all(
      ActiveRecord::Base.sanitize_sql_array([ "#{union_sql} ORDER BY sorted_at DESC, item_type ASC, id DESC LIMIT ? OFFSET ?",
                                              user.id, user.id, PER_PAGE, offset ])
    ).to_a
    notifications = Notification.where(id: ids_of(rows, "notification")).index_by(&:id)
    announcements = Announcement.where(id: ids_of(rows, "announcement")).index_by(&:id)
    @receipts = AnnouncementReceipt.where(user: user, announcement_id: announcements.keys).index_by(&:announcement_id)
    rows.filter_map do |row|
      row["item_type"] == "notification" ? notifications[row["id"]] : announcements[row["id"]]
    end
  end

  def total
    ActiveRecord::Base.connection.select_value(
      ActiveRecord::Base.sanitize_sql_array([ "SELECT COUNT(*) FROM (#{union_sql}) AS feed", user.id, user.id ])
    ).to_i
  end

  def unread_count
    user.notifications.shown.unread.count + visible_announcements.where(<<~SQL.squish).count
      NOT EXISTS (SELECT 1 FROM announcement_receipts r WHERE r.announcement_id = announcements.id
                  AND r.user_id = #{user.id.to_i} AND (r.read_at IS NOT NULL OR r.deleted_at IS NOT NULL))
    SQL
  end

  # Read state of an announcement for this user (after #page).
  def announcement_read?(announcement)
    @receipts&.dig(announcement.id)&.read_at.present?
  end

  def visible_announcements
    Announcement.visible_to(user)
  end

  private
    def union_sql
      <<~SQL.squish
        SELECT 'notification' AS item_type, n.id, n.created_at AS sorted_at
          FROM notifications n WHERE n.user_id = ? AND n.deleted_at IS NULL
        UNION ALL
        SELECT 'announcement' AS item_type, a.id, GREATEST(a.published_at, COALESCE(a.starts_at, a.published_at)) AS sorted_at
          FROM announcements a
          LEFT JOIN announcement_receipts r ON r.announcement_id = a.id AND r.user_id = ?
          WHERE a.id IN (#{visible_announcements.select(:id).to_sql}) AND r.deleted_at IS NULL
      SQL
    end

    def ids_of(rows, type)
      rows.select { |r| r["item_type"] == type }.map { |r| r["id"] }
    end
end
