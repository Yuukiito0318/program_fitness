# 4-3 ユーザー情報の変更履歴：変えた項目の名前と日時だけ（変更前後の値は残さない）
class CreateUserChangeEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :user_change_events do |t|
      t.references :user, null: false, foreign_key: true
      t.string :fields, array: true, null: false, default: []
      t.datetime :created_at, null: false
    end
    add_index :user_change_events, %i[user_id created_at]
  end
end
