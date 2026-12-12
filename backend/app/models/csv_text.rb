# The CSV text format shared by every CSV the app makes (the training log CSV, W1, and the operator list CSVs, 4-1):
# - UTF-8 with a BOM so Excel opens it without garbled characters; CRLF line ends.
# - Fields are quoted when needed (RFC 4180). A field starting with = + - @ (or a tab / CR) gets a leading "'" so
#   Excel does not run it as a formula (CSV injection).
# Written without the csv gem (not bundled with Ruby 3.4; no new gems were allowed).
module CsvText
  BOM = "\uFEFF".freeze

  # rows: arrays of values (the first one is usually the header). Returns the whole file as a String.
  def self.generate(rows)
    BOM + rows.map { |row| row.map { |v| field(v) }.join(",") }.join("\r\n") + "\r\n"
  end

  def self.field(value)
    text = value.to_s
    text = "'#{text}" if text.match?(/\A[=+\-@\t\r]/)
    text.match?(/[",\r\n]/) || text.start_with?(" ") || text.end_with?(" ") ? %("#{text.gsub('"', '""')}") : text
  end
end
