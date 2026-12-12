# One exercise performed in a training log: the actual sets (weight kg × reps) and, since D4 (2026-12-12), the
# time (minutes) and distance (km) actually done. exercise_key / exercise_name come from the purchased-program
# snapshot (DemoProgramAccess#snapshot).
#
# Required input (assumption, D4): at least one of 「セット」「時間」「距離」 (a walk can be recorded with only the
# time). A set needs both weight and reps, as before.
class TrainingLogExercise < ApplicationRecord
  # Technical limits (not in the spec; provisional). Weight unit is kg; 0 = bodyweight.
  MAX_SETS = 20
  WEIGHT_RANGE = 0..1000
  REPS_RANGE = 1..999
  # D4 (assumption): the same ranges as the program's time / distance.
  DURATION_RANGE = ProgramExercise::DURATION_RANGE
  DISTANCE_RANGE = ProgramExercise::DISTANCE_RANGE

  belongs_to :training_log, inverse_of: :exercises

  validates :position, :exercise_key, presence: true
  validate :sets_are_valid
  validate :time_and_distance_are_valid

  # Input: [{ weight:, reps: }] (numbers or strings, full-width digits allowed).
  # Values that cannot be parsed are kept as given so validation can report them.
  def self.normalize_sets(raw)
    Array(raw).first(MAX_SETS + 1).map do |s|
      { "weight" => parse_weight(s[:weight] || s["weight"]), "reps" => parse_reps(s[:reps] || s["reps"]) }
    end
  end

  def self.parse_weight(value)
    str = value.to_s.strip.tr("０-９．", "0-9.")
    return nil if str.empty?
    return str unless str.match?(/\A\d+(\.\d{1,2})?\z/)

    f = BigDecimal(str).to_f
    f == f.to_i ? f.to_i : f
  end

  def self.parse_reps(value)
    str = value.to_s.strip.tr("０-９", "0-9")
    return nil if str.empty?

    str.match?(/\A\d+\z/) ? str.to_i : str
  end

  # Time / distance: nil when empty; a number when it parses (full-width digits allowed); else kept as given so
  # validation can report it (the column cast would turn text into nil).
  def self.parse_number(value)
    str = value.to_s.strip.tr("０-９．", "0-9.")
    return nil if str.empty?

    str.match?(/\A\d+(\.\d+)?\z/) ? BigDecimal(str) : str
  end

  def duration_minutes=(value)
    # The integer column would silently drop decimals (30.5 → 30), so a non-integer is refused instead.
    @invalid_duration = value.is_a?(String) || (value.is_a?(Numeric) && value != value.to_i)
    super(@invalid_duration ? nil : value)
  end

  def distance_km=(value)
    @invalid_distance = value.is_a?(String) || (value.is_a?(Numeric) && (value * 100).to_i != value * 100)
    super(@invalid_distance ? nil : value)
  end

  private
    def sets_are_valid
      list = sets.is_a?(Array) ? sets : []
      if list.empty?
        errors.add(:base, "セット・時間・距離のどれかを入力してください") if duration_minutes.nil? && distance_km.nil? && !@invalid_duration && !@invalid_distance
      elsif list.size > MAX_SETS
        errors.add(:base, "セットは#{MAX_SETS}セットまでです")
      end
      list.first(MAX_SETS).each.with_index(1) do |s, n|
        w = s["weight"]
        r = s["reps"]
        unless w.is_a?(Numeric) && WEIGHT_RANGE.cover?(w)
          errors.add(:base, "#{n}セット目の重量は#{WEIGHT_RANGE.min}〜#{WEIGHT_RANGE.max}kg（小数点以下2桁まで。自重は0）で入力してください")
        end
        unless r.is_a?(Integer) && REPS_RANGE.cover?(r)
          errors.add(:base, "#{n}セット目の回数は#{REPS_RANGE.min}〜#{REPS_RANGE.max}の整数で入力してください")
        end
      end
    end

    def time_and_distance_are_valid
      if @invalid_duration || (duration_minutes && !DURATION_RANGE.cover?(duration_minutes))
        errors.add(:base, "時間は#{DURATION_RANGE.min}〜#{DURATION_RANGE.max}分の整数で入力してください")
      end
      return unless @invalid_distance || (distance_km && !DISTANCE_RANGE.cover?(distance_km.to_f))

      errors.add(:base, "距離は#{DISTANCE_RANGE.min}〜#{DISTANCE_RANGE.max.to_i}km（小数点以下2桁まで）で入力してください")
    end
end
