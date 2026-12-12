# One exercise in a training day (spec: 種目順、セット数、レップ数、重量などを登録する).
# reps / weight are free text so ranges ("8〜10"), "AMRAP", or "%1RM" can be written. Provisional.
# D3: 時間（分）と距離（km）も登録できる（どのジャンルでも使える）。範囲は仮定: 1〜600分、0.01〜100km（小数2桁）。
# Required input (assumption): the name only, as before; sets / reps / weight / time / distance are all optional.
class ProgramExercise < ApplicationRecord
  NAME_MAX_LENGTH = 100
  SETS_RANGE = 1..20
  REPS_MAX_LENGTH = 20
  WEIGHT_MAX_LENGTH = 50
  REST_MAX_LENGTH = 20
  NOTE_MAX_LENGTH = 500
  DURATION_RANGE = 1..600
  DISTANCE_RANGE = 0.01..100

  belongs_to :program_day, inverse_of: :exercises

  normalizes :name, with: ->(v) { v.strip }
  normalizes :reps, :weight, :rest, :note, with: ->(v) { v.strip.presence }

  validates :position, presence: true
  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
  validates :sets, numericality: { only_integer: true,
                                   greater_than_or_equal_to: SETS_RANGE.min,
                                   less_than_or_equal_to: SETS_RANGE.max }, allow_nil: true
  validates :reps, length: { maximum: REPS_MAX_LENGTH }
  validates :weight, length: { maximum: WEIGHT_MAX_LENGTH }
  validates :rest, length: { maximum: REST_MAX_LENGTH }
  validates :note, length: { maximum: NOTE_MAX_LENGTH }
  validates :duration_minutes, numericality: { only_integer: true,
                                               greater_than_or_equal_to: DURATION_RANGE.min,
                                               less_than_or_equal_to: DURATION_RANGE.max }, allow_nil: true
  validates :distance_km, numericality: { greater_than_or_equal_to: DISTANCE_RANGE.min,
                                          less_than_or_equal_to: DISTANCE_RANGE.max }, allow_nil: true
  validate :distance_has_two_decimals_at_most

  private
    # The column has 2 decimals; a value with more would be silently rounded, so it is refused instead.
    def distance_has_two_decimals_at_most
      raw = distance_km_before_type_cast
      return if raw.blank? || raw.is_a?(Numeric) && (raw * 100).round == raw * 100
      return if raw.to_s.strip.match?(/\A\d+(\.\d{1,2})?\z/)

      errors.add(:distance_km, :too_many_decimals)
    end
end
