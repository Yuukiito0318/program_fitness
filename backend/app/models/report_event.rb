# One operator action on a report: status change and the note (who / when). Append-only.
class ReportEvent < ApplicationRecord
  belongs_to :report
  belongs_to :admin_user

  validates :from_status, :to_status, presence: true

  before_update { raise ActiveRecord::ReadOnlyRecord, "report events are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "report events are append-only" }
end
