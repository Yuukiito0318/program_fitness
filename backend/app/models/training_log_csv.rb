# CSV of the user's training logs (W1: トレーニングメモを退会前にダウンロードできる).
#
# - One row per exercise of each log (a log with no exercises gets one row with empty exercise columns).
# - Columns: 実施日, プログラム名, 種目名, セット数, 重量（kg）, 回数, コメント, 時間（分）, 距離（km）, 食事のメモ.
#   The last three were added on 2026-12-12 (D4) at the end, so the existing columns keep their positions.
#   食事のメモ = the log's meal note, repeated on every row of that log like コメント.
#   Weight and reps of each set are listed in set order, separated by " / " (e.g. "100 / 100 / 90"), so one row
#   holds all the sets of the exercise (assumption: the decision lists weight / reps / sets as columns).
#   コメント = the log's note (体調など), repeated on every row of that log.
# - The text format (UTF-8 with a BOM, CRLF, quoting, formula neutralizing) is CsvText, shared with the operator CSVs.
class TrainingLogCsv
  HEADER = %w[実施日 プログラム名 種目名 セット数 重量（kg） 回数 コメント 時間（分） 距離（km） 食事のメモ].freeze

  def self.generate(logs)
    rows = [ HEADER ]
    logs.each do |log|
      program = log.demo_program_access&.title
      exercises = log.exercises.to_a
      if exercises.empty?
        rows << [ log.trained_on.iso8601, program, nil, nil, nil, nil, log.note, nil, nil, log.meal_note ]
        next
      end
      exercises.each do |ex|
        sets = Array(ex.sets)
        rows << [ log.trained_on.iso8601, program, ex.exercise_name, sets.size,
                  sets.map { |s| format_number(s["weight"]) }.join(" / "),
                  sets.map { |s| s["reps"].to_s }.join(" / "),
                  log.note, ex.duration_minutes, ex.distance_km && format_number(ex.distance_km.to_f), log.meal_note ]
      end
    end
    CsvText.generate(rows)
  end

  def self.format_number(value)
    number = value.is_a?(String) ? (Float(value, exception: false) || value) : value
    number.is_a?(Float) && number == number.floor ? number.to_i.to_s : number.to_s
  end

  def self.field(value) = CsvText.field(value)
end
