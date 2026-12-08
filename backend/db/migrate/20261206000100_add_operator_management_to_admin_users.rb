# 運営者・権限の管理（A1-A7）
# - operator_management_access: invite operators, change permissions, disable / enable, read the audit log (A1)
# - invitations (A2): invitation_sent_at (the invitation link is a signed token tied to it and to the password, so a
#   re-sent invitation invalidates the old link and setting the password uses it up), invited_by.
#   password_set_at: nil = invited, cannot log in yet. Existing operators are marked as having set their password.
# - disabled_reason (A4): the reason of the current disable (the history is in admin_audit_logs)
class AddOperatorManagementToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :admin_users, bulk: true do |t|
      t.boolean :operator_management_access, default: false, null: false
      t.datetime :invitation_sent_at
      t.references :invited_by, foreign_key: { to_table: :admin_users }
      t.datetime :password_set_at
      t.text :disabled_reason
    end

    reversible do |dir|
      dir.up { execute "UPDATE admin_users SET password_set_at = created_at" }
    end
  end
end
