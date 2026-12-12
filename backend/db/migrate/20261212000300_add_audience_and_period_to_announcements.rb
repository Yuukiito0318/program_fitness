# 4-5 お知らせの対象・期間。既存のお知らせは audience = "all"・期間なし（今までどおり全員に、配信してからずっと表示）。
class AddAudienceAndPeriodToAnnouncements < ActiveRecord::Migration[8.1]
  def change
    add_column :announcements, :audience, :string, null: false, default: "all"
    add_column :announcements, :starts_at, :datetime
    add_column :announcements, :ends_at, :datetime
  end
end
