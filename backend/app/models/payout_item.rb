# One order in a recorded payment (Payout), with the amounts as of the recording. An order is paid only once (DB unique index).
class PayoutItem < ApplicationRecord
  belongs_to :payout
  belongs_to :demo_program_access
end
