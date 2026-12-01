# Program sale status history (spec 共通原則: 状態遷移を記録する). Append-only.
# actor_type: "seller" (the program owner from the screens) / "dev_command" (rails dev:publish_program etc.)
class CreateProgramStatusEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :program_status_events do |t|
      t.references :program, null: false, foreign_key: { on_delete: :cascade }
      t.string :actor_type, null: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :from_status, null: false
      t.string :to_status, null: false
      t.datetime :created_at, null: false
    end
    add_index :program_status_events, %i[program_id created_at]
  end
end
