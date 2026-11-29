# JSON for a program the user may record training for (from the access snapshot, not the live program).
# Contains no payment information.
module TrainingProgramJson
  extend ActiveSupport::Concern

  private
    def training_program_json(access, with_days: true)
      json = {
        access_id: access.id,
        title: access.title,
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
            exercises: Array(day["exercises"]).map { |ex| ex.slice("key", "name", "sets", "reps", "weight") }
          }
        end
      )
    end
end
