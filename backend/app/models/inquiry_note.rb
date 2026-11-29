# Operator-only internal note on an inquiry. Never shown to users or included in emails. Append-only.
class InquiryNote < ApplicationRecord
  belongs_to :inquiry
  belongs_to :admin_user

  normalizes :body, with: ->(v) { v.strip }

  validates :body, presence: true, length: { maximum: 2000 }

  before_update { raise ActiveRecord::ReadOnlyRecord, "inquiry notes are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "inquiry notes are append-only" }
end
