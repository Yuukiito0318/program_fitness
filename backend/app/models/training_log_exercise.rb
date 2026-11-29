# One exercise performed in a training log, with the actual sets (weight kg × reps).
# exercise_key / exercise_name come from the purchased-program snapshot (DemoProgramAccess#snapshot).
class TrainingLogExercise < ApplicationRecord
  # Technical limits (not in the spec; provisional). Weight unit is kg; 0 = bodyweight.
  MAX_SETS = 20
  WEIGHT_RANGE = 0..1000
  REPS_RANGE = 1..999

  belongs_to :training_log, inverse_of: :exercises

  validates :position, :exercise_key, presence: true
  validate :sets_are_valid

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

  private
    def sets_are_valid
      list = sets.is_a?(Array) ? sets : []
      if list.empty?
        errors.add(:base, "セットを1つ以上入力してください")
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
end
