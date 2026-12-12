# トレーニングメモ (spec 4章): one training day of a user for one program the user may record for.
#
# - Private to the user: every query in the API is scoped to current_user.training_logs.
# - Recording requires an access owned by the user that is still recordable (DemoProgramAccess#recordable?).
#   Purchases are demo orders (DemoProgramAccess): not recordable while a refund is under review or after it is
#   refunded. Real purchases / payments are not implemented.
# - Exercises refer to the access snapshot, never to the live program, so the purchased content is unchanged.
# - No card, bank account, or demo checkout data is stored.
class TrainingLog < ApplicationRecord
  # Technical limits (not in the spec; provisional).
  NOTE_MAX_LENGTH = 200
  MEAL_NOTE_MAX_LENGTH = 1000 # D4 その日の食事のメモ（自由記述）。プログラムの食事のメモと同じ長さ（仮定）。体重は記録しない
  MAX_EXERCISES = 30
  PER_PAGE = 20

  belongs_to :user
  belongs_to :demo_program_access
  has_many :exercises, -> { order(:position) }, class_name: "TrainingLogExercise",
                                                 dependent: :destroy, inverse_of: :training_log, autosave: true

  normalizes :note, :meal_note, with: ->(v) { v.strip.presence }

  validates :trained_on, presence: true
  validates :note, length: { maximum: NOTE_MAX_LENGTH }
  validates :meal_note, length: { maximum: MEAL_NOTE_MAX_LENGTH }
  validate :trained_on_not_in_future
  validate :access_is_recordable_by_user
  validate :exercises_are_valid

  def active_exercises
    exercises.reject(&:marked_for_destruction?)
  end

  # Replaces the exercises with the sent list (in order).
  # list: [{ key:, sets: [{ weight:, reps: }], duration_minutes:, distance_km: }] (time / distance: D4)
  def replace_exercises(list)
    exercises.each(&:mark_for_destruction)
    Array(list).first(MAX_EXERCISES + 1).each_with_index do |ex, i|
      key = ex[:key].to_s
      exercises.build(
        position: i + 1,
        exercise_key: key,
        exercise_name: demo_program_access&.snapshot_exercise(key)&.dig("name").to_s,
        sets: TrainingLogExercise.normalize_sets(ex[:sets]),
        duration_minutes: TrainingLogExercise.parse_number(ex[:duration_minutes]),
        distance_km: TrainingLogExercise.parse_number(ex[:distance_km])
      )
    end
  end

  private
    def trained_on_not_in_future
      errors.add(:trained_on, :in_future) if trained_on && trained_on > Date.current
    end

    def access_is_recordable_by_user
      access = demo_program_access
      return if access && access.user_id == user_id && access.recordable?

      errors.add(:base, "このプログラムには記録できません（閲覧権限が有効な購入済みプログラムだけ記録できます）")
    end

    def exercises_are_valid
      list = active_exercises
      if list.empty?
        errors.add(:exercises, :too_few)
      elsif list.size > MAX_EXERCISES
        errors.add(:exercises, :too_many, count: MAX_EXERCISES)
      end
      keys = list.map(&:exercise_key)
      errors.add(:exercises, :duplicated) if keys.uniq.size != keys.size
      list.each do |ex|
        next if demo_program_access&.snapshot_exercise(ex.exercise_key)

        ex.errors.add(:base, "この種目は購入したプログラムに含まれていません")
        errors.add(:exercises, :invalid)
      end
    end
end
