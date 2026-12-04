# One change of a program's sale status (who / when / from → to, and the reason for operator actions).
# Append-only.
class ProgramStatusEvent < ApplicationRecord
  # withdrawal: the seller withdrew (or an operator withdrew them) and the program on sale was suspended (W4).
  # user = the withdrawn seller; admin_user = the operator for an operator withdrawal.
  ACTOR_TYPES = %w[seller dev_command admin withdrawal].freeze

  belongs_to :program
  belongs_to :user, optional: true
  belongs_to :admin_user, optional: true

  validates :actor_type, inclusion: { in: ACTOR_TYPES }
  validates :from_status, :to_status, presence: true
  validates :admin_user, :reason, presence: true, if: -> { actor_type == "admin" }

  before_update { raise ActiveRecord::ReadOnlyRecord, "program status events are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "program status events are append-only" }
end
