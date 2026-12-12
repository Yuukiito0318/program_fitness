# JSON for a program the user may record training for (from the access snapshot, not the live program).
# Contains no payment information.
module TrainingProgramJson
  extend ActiveSupport::Concern

  private
    def training_program_json(access, with_days: true)
      json = {
        access_id: access.id,
        title: access.title,
        genre: access.genre, # D1 (older snapshots = 筋トレ)
        genre_label: access.genre_label,
        recordable: access.recordable?,
        # Not a real purchase: development-only stand-in (see DemoProgramAccess).
        access_kind: "dev_demo",
        granted_at: access.granted_at.iso8601
      }
      return json unless with_days

      json.merge(
        days: access.days.map do |day|
          {
            name: day["name"],
            meal_note: day["meal_note"],
            exercises: Array(day["exercises"]).map do |ex|
              ex.slice("key", "name", "sets", "reps", "weight", "duration_minutes", "distance_km")
            end
          }
        end
      )
    end
end
