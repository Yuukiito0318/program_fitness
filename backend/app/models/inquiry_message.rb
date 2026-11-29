# One message in an inquiry: the user's inquiry text or an operator reply. Append-only.
# The body is plain text: the frontend shows it as text and email templates escape it.
class InquiryMessage < ApplicationRecord
  SENDER_TYPES = %w[user admin].freeze

  belongs_to :inquiry
  belongs_to :admin_user, optional: true

  normalizes :body, with: ->(v) { v.strip }

  validates :sender_type, inclusion: { in: SENDER_TYPES }
  validates :body, presence: true, length: { maximum: Inquiry::BODY_MAX_LENGTH }
  validates :admin_user, presence: true, if: -> { sender_type == "admin" }

  before_update { raise ActiveRecord::ReadOnlyRecord, "inquiry messages are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "inquiry messages are append-only" }
end
