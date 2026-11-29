# トレーニングメモ: one training day of a user, for one program the user may record for.
# Each exercise row refers to an exercise of the access snapshot (exercise_key) and copies its name.
# sets: [{ "weight" => 60.0, "reps" => 10 }, ...] (weight in kg).
# No card / bank / payment information is stored here.
class CreateTrainingLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :training_logs do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :demo_program_access, null: false, foreign_key: true
      t.date :trained_on, null: false
      t.string :note
      t.timestamps
    end
    add_index :training_logs, %i[user_id trained_on]

    create_table :training_log_exercises do |t|
      t.references :training_log, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false
      t.string :exercise_key, null: false
      t.string :exercise_name, null: false
      t.jsonb :sets, null: false, default: []
      t.timestamps
    end
    add_index :training_log_exercises, :exercise_name
  end
end
