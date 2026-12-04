# CSV of the user's training logs (W1: トレーニングメモを退会前にダウンロードできる).
#
# - One row per exercise of each log (a log with no exercises gets one row with empty exercise columns).
# - Columns: 実施日, プログラム名, 種目名, セット数, 重量（kg）, 回数, コメント.
#   Weight and reps of each set are listed in set order, separated by " / " (e.g. "100 / 100 / 90"), so one row
#   holds all the sets of the exercise (assumption: the decision lists weight / reps / sets as columns).
#   コメント = the log's note (体調など), repeated on every row of that log.
# - UTF-8 with a BOM so Excel opens it without garbled characters; CRLF line ends.
# - Fields are quoted when needed (RFC 4180). A field starting with = + - @ (or a tab / CR) gets a leading "'" so
#   Excel does not run it as a formula (CSV injection).
# Written without the csv gem (not bundled with Ruby 3.4; no new gems were allowed).
class TrainingLogCsv
  BOM = "﻿".freeze
  HEADER = %w[実施日 プログラム名 種目名 セット数 重量（kg） 回数 コメント].freeze

  def self.generate(logs)
    rows = [ HEADER ]
    logs.each do |log|
      program = log.demo_program_access&.title
      exercises = log.exercises.to_a
      if exercises.empty?
        rows << [ log.trained_on.iso8601, program, nil, nil, nil, nil, log.note ]
        next
      end
      exercises.each do |ex|
        sets = Array(ex.sets)
        rows << [ log.trained_on.iso8601, program, ex.exercise_name, sets.size,
                  sets.map { |s| format_number(s["weight"]) }.join(" / "),
                  sets.map { |s| s["reps"].to_s }.join(" / "),
                  log.note ]
      end
    end
    BOM + rows.map { |row| row.map { |v| field(v) }.join(",") }.join("\r\n") + "\r\n"
  end

  def self.format_number(value)
    number = value.is_a?(String) ? (Float(value, exception: false) || value) : value
    number.is_a?(Float) && number == number.floor ? number.to_i.to_s : number.to_s
  end

  def self.field(value)
    text = value.to_s
    text = "'#{text}" if text.match?(/\A[=+\-@\t\r]/)
    text.match?(/[",\r\n]/) || text.start_with?(" ") || text.end_with?(" ") ? %("#{text.gsub('"', '""')}") : text
  end
end
