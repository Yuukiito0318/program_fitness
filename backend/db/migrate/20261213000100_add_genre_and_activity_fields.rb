# ダイエット・健康系（決定 D1〜D4）。列を足すだけで、既存の行は書き換えない。
# - programs.genre: 既存のプログラムは初期値 "training"（筋トレ）になる（D1）
# - program_exercises.duration_minutes / distance_km: 種目ごとの時間（分）・距離（km）（D3）
# - program_days.meal_note: 日ごとの食事のメモ（D3）
# - training_log_exercises.duration_minutes / distance_km: 実施した時間・距離（D4）
# - training_logs.meal_note: その日の食事のメモ（D4。体重は記録しない）
class AddGenreAndActivityFields < ActiveRecord::Migration[8.1]
  def change
    add_column :programs, :genre, :string, null: false, default: "training"
    add_index :programs, :genre

    add_column :program_exercises, :duration_minutes, :integer
    add_column :program_exercises, :distance_km, :decimal, precision: 5, scale: 2
    add_column :program_days, :meal_note, :text

    add_column :training_log_exercises, :duration_minutes, :integer
    add_column :training_log_exercises, :distance_km, :decimal, precision: 5, scale: 2
    add_column :training_logs, :meal_note, :text
  end
end
