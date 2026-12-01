# Operator suspension (運営停止) and its release are recorded as program status events by an operator, with a
# required reason. actor_type "admin" uses admin_user_id; seller / dev_command events leave these empty.
class AddAdminFieldsToProgramStatusEvents < ActiveRecord::Migration[8.1]
  def change
    add_reference :program_status_events, :admin_user, foreign_key: true
    add_column :program_status_events, :reason, :text
  end
end
