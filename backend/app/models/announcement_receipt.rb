# One user's state for one announcement: read (opened) and / or hidden from their own list (N3, N4).
# No row means unread and shown. Hiding affects only this user.
class AnnouncementReceipt < ApplicationRecord
  belongs_to :announcement
  belongs_to :user

  def self.for(user, announcement)
    find_or_create_by!(user: user, announcement: announcement)
  rescue ActiveRecord::RecordNotUnique
    find_by!(user: user, announcement: announcement)
  end
end
