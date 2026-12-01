# 通報（spec 4章・5章 + decisions R1-R8, 2026-12-01）.
#
# reports: one report by a logged-in user about a program, a review, or a user.
# - program_id / review_id: the target, or for a user report the clue it was made from (program seller /
#   review author). Nullified if the row is ever removed; the snapshot keeps what was reported.
# - reported_user_id: the user concerned (seller of the program, author of the review, or the reported user).
# - target_key: "program:<id>" / "review:<id>" / "user:<id>". R4: one open / in-progress report per reporter
#   and target, enforced by the partial unique index.
# - snapshot: the target's content at report time (title, review rating / body, nickname ...).
# report_events: operator status changes and notes (append-only).
class CreateReports < ActiveRecord::Migration[8.1]
  def change
    create_table :reports do |t|
      t.references :reporter, null: false, foreign_key: { to_table: :users }
      t.string :target_kind, null: false
      t.string :target_key, null: false
      t.string :context
      t.references :program, foreign_key: { on_delete: :nullify }
      t.references :review, foreign_key: { on_delete: :nullify }
      t.references :reported_user, null: false, foreign_key: { to_table: :users }
      t.string :reason_category, null: false
      t.text :detail, null: false
      t.string :source_url
      t.string :status, null: false, default: "open"
      t.jsonb :snapshot, null: false, default: {}
      t.timestamps
    end
    add_index :reports, %i[reporter_id target_key], unique: true, where: "status IN ('open', 'in_progress')",
                                                    name: "index_reports_one_active_per_reporter_and_target"
    add_index :reports, %i[status created_at]
    add_index :reports, :target_key

    create_table :report_events do |t|
      t.references :report, null: false, foreign_key: true
      t.references :admin_user, null: false, foreign_key: true
      t.string :from_status, null: false
      t.string :to_status, null: false
      t.text :note
      t.datetime :created_at, null: false
    end
  end
end
