# Development-only stand-in for "purchased program access" (購入済みプログラムの閲覧権限).
#
# Purchases, payment states and refunds are NOT implemented. This table is not purchase data and holds
# no payment information. Rows are created only by `rails dev:grant_program_access` in development, and
# DemoProgramAccess.usable ignores them outside development/test.
#
# snapshot: the program content at grant time (days / exercises / planned sets), so later edits or deletion
# of the program never change what the access (and the training logs tied to it) refer to.
class CreateDemoProgramAccesses < ActiveRecord::Migration[8.1]
  def change
    create_table :demo_program_accesses do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :program, foreign_key: { on_delete: :nullify }
      t.jsonb :snapshot, null: false
      t.datetime :granted_at, null: false
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :demo_program_accesses, %i[user_id program_id], unique: true, where: "revoked_at IS NULL",
                                                               name: "index_demo_program_accesses_active_unique"
  end
end
