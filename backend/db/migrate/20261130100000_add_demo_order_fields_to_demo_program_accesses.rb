# Demo order details for the development-only demo access, needed by the refund request demo
# (purchase completion time for the 72-hour window, order number, price, payment method label, seller).
#
# Still NOT real purchase data: no payment is made and no card / bank information exists anywhere.
# payment_method is only a label ("card" / "konbini") for display.
class AddDemoOrderFieldsToDemoProgramAccesses < ActiveRecord::Migration[8.1]
  def up
    change_table :demo_program_accesses, bulk: true do |t|
      t.string :order_number
      t.integer :price
      t.string :payment_method
      t.datetime :purchased_at
      t.references :seller, foreign_key: { to_table: :users, on_delete: :nullify }
    end

    # Backfill rows granted before this migration (development data only).
    execute <<~SQL.squish
      UPDATE demo_program_accesses
      SET purchased_at = granted_at,
          payment_method = 'card',
          order_number = 'DEMO-' || to_char(granted_at, 'YYYYMMDD') || '-' || lpad(id::text, 6, '0')
    SQL
    execute <<~SQL.squish
      UPDATE demo_program_accesses a
      SET price = p.price, seller_id = p.user_id
      FROM programs p
      WHERE p.id = a.program_id
    SQL

    change_column_null :demo_program_accesses, :order_number, false
    change_column_null :demo_program_accesses, :payment_method, false
    change_column_null :demo_program_accesses, :purchased_at, false
    add_index :demo_program_accesses, :order_number, unique: true
  end

  def down
    remove_index :demo_program_accesses, :order_number
    change_table :demo_program_accesses, bulk: true do |t|
      t.remove_references :seller, foreign_key: { to_table: :users }
      t.remove :order_number, :price, :payment_method, :purchased_at
    end
  end
end
