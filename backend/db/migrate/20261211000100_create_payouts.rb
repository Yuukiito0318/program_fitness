# 販売者への支払い（デモ）の記録（段階3）. A record only: no money moves.
# payouts      : one recorded payment to a seller for the orders of one week (amounts as of the recording)
# payout_items : the orders in it. An order can be paid only once (unique index).
# admin_users.payout_management_access : may record payments
class CreatePayouts < ActiveRecord::Migration[8.1]
  def change
    create_table :payouts do |t|
      t.references :seller, null: false, foreign_key: { to_table: :users }
      t.references :recorded_by, null: false, foreign_key: { to_table: :admin_users }
      t.date :week_start, null: false
      t.date :week_end, null: false
      t.integer :amount, null: false
      t.integer :orders_count, null: false
      t.datetime :paid_at, null: false
      t.timestamps
      t.index [ :paid_at, :id ]
    end

    create_table :payout_items do |t|
      t.references :payout, null: false, foreign_key: true
      t.references :demo_program_access, null: false, foreign_key: true, index: { unique: true }
      t.integer :price, null: false
      t.integer :platform_fee, null: false
      t.integer :seller_amount, null: false
      t.datetime :created_at, null: false
    end

    add_column :admin_users, :payout_management_access, :boolean, null: false, default: false
  end
end
