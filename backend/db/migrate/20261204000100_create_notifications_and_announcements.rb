# 通知（N1-N9）
#   notifications           : one row per event for one user (purchase, refund, inquiry reply, operator action).
#                             The text is built from kind + params when shown (Notification::KINDS), so the wording
#                             lives in one place. read_at = opened, deleted_at = removed by the user (N4).
#   announcements           : 運営からのお知らせ (N5-N8). One row per announcement for everyone: never copied per user.
#   announcement_receipts   : per user read / hidden state of an announcement, created only when the user opens or
#                             hides it (no row = unread and shown).
class CreateNotificationsAndAnnouncements < ActiveRecord::Migration[8.1]
  def change
    create_table :notifications do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :kind, null: false
      t.jsonb :params, null: false, default: {}
      t.string :link_path
      t.datetime :read_at
      t.datetime :deleted_at
      t.timestamps
      t.index %i[user_id deleted_at created_at], name: "index_notifications_for_list"
    end

    create_table :announcements do |t|
      t.string :title, null: false
      t.text :body, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :published_at
      # Set when the title / body change after publishing (shown to users as 「更新：日時」, N7)
      t.datetime :content_updated_at
      t.references :created_by, null: false, foreign_key: { to_table: :admin_users }
      t.references :updated_by, null: false, foreign_key: { to_table: :admin_users }
      t.timestamps
      t.index %i[status published_at]
    end

    create_table :announcement_receipts do |t|
      t.references :announcement, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :read_at
      t.datetime :deleted_at
      t.timestamps
      t.index %i[announcement_id user_id], unique: true
    end
  end
end
