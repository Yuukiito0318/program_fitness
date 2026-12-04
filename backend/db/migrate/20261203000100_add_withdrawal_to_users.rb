# 退会 (withdrawal): when, by whom (the user or an operator), the operator's reason, and when the personal data was
# erased after the retention period (W7, W8). birth_date / training_started_on become nullable because they are
# cleared on erasure (the model still requires them for every user whose data has not been erased).
class AddWithdrawalToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.datetime :withdrawn_at
      t.string :withdrawal_kind
      t.text :withdrawal_reason
      t.references :withdrawn_by, foreign_key: { to_table: :admin_users }
      t.datetime :personal_data_erased_at
      t.index :withdrawn_at
    end
    change_column_null :users, :birth_date, true
    change_column_null :users, :training_started_on, true
  end
end
