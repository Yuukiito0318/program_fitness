# P2: password_reset_sent_at — the password-reset link is a signed token tied to it and to the password (like the
#     invitation), so a re-sent reset email invalidates the old link and setting the password uses it up.
# P7: announcement retraction (配信取り消し) — who, when and why. Retracted announcements disappear from every user's
#     list and cannot be edited or published again.
class AddPasswordResetAndAnnouncementRetraction < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :password_reset_sent_at, :datetime

    change_table :announcements, bulk: true do |t|
      t.datetime :retracted_at
      t.references :retracted_by, foreign_key: { to_table: :admin_users }
      t.text :retraction_reason
    end
  end
end
