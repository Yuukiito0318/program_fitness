# An inquiry to the operators (spec: 問い合わせカテゴリーを選び、運営へ問い合わせる).
#
# Policy (confirmed):
# - status: open 未対応 / in_progress 対応中 / resolved 対応済み. A reply alone does not resolve it;
#   operators change the status. A user follow-up on a resolved inquiry sets it back to open.
# - source: member (sent while logged in) / guest (contact form without login, e.g. suspended users).
#   Guest inquiries have no user; replies are emailed to contact_email. matched_user is for operators only.
# - Messages, notes and events are append-only history.
# - Internal notes and the assigned operator are never exposed to users.
class Inquiry < ApplicationRecord
  CATEGORIES = {
    "account" => "アカウント・ログイン",
    "program" => "プログラム",
    "purchase" => "購入・返金",
    "training_log" => "トレーニング記録",
    "bug" => "不具合",
    "other" => "その他"
  }.freeze

  STATUS_LABELS = { "open" => "未対応", "in_progress" => "対応中", "resolved" => "対応済み" }.freeze

  SUBJECT_MAX_LENGTH = 100
  BODY_MAX_LENGTH = 5000
  CONTACT_NAME_MAX_LENGTH = 50

  belongs_to :user, optional: true
  belongs_to :matched_user, class_name: "User", optional: true
  belongs_to :assigned_admin, class_name: "AdminUser", optional: true
  has_many :messages, -> { order(:created_at, :id) }, class_name: "InquiryMessage", dependent: :restrict_with_exception
  has_many :notes, -> { order(:created_at, :id) }, class_name: "InquiryNote", dependent: :restrict_with_exception
  has_many :events, -> { order(:created_at, :id) }, class_name: "InquiryEvent", dependent: :restrict_with_exception

  enum :status, { open: "open", in_progress: "in_progress", resolved: "resolved" }, default: "open", validate: true
  enum :source, { member: "member", guest: "guest" }, default: "member", validate: true

  normalizes :subject, with: ->(v) { v.strip }
  normalizes :contact_name, with: ->(v) { v.strip.presence }
  normalizes :contact_email, with: ->(v) { v.strip.downcase.presence }

  validates :category, inclusion: { in: CATEGORIES.keys }
  validates :subject, presence: true, length: { maximum: SUBJECT_MAX_LENGTH }
  validates :last_message_at, presence: true
  validates :user, presence: true, if: :member?
  validates :contact_email, presence: true, length: { maximum: 255 },
                            format: { with: URI::MailTo::EMAIL_REGEXP }, if: :guest?
  validates :contact_name, length: { maximum: CONTACT_NAME_MAX_LENGTH }

  # Logged-in user: creates the inquiry with its first message and a "created" event in one transaction.
  def self.submit!(user:, category:, subject:, body:)
    transaction do
      inquiry = create!(user: user, source: :member, category: category, subject: subject, last_message_at: Time.current)
      inquiry.messages.create!(sender_type: "user", body: body)
      inquiry.events.create!(actor_type: "user", actor_id: user.id, action: "created")
      inquiry
    end
  end

  # Contact form without login. The matched account (if any) is recorded for operators only.
  def self.submit_as_guest!(contact_email:, contact_name:, category:, subject:, body:)
    transaction do
      inquiry = create!(source: :guest, contact_email: contact_email, contact_name: contact_name,
                        matched_user: User.find_by(email_address: contact_email.to_s.strip.downcase),
                        category: category, subject: subject, last_message_at: Time.current)
      inquiry.messages.create!(sender_type: "user", body: body)
      inquiry.events.create!(actor_type: "guest", action: "created")
      inquiry
    end
  end

  # The user adds a follow-up to their own inquiry. A resolved inquiry goes back to "open".
  def add_user_message!(body)
    transaction do
      message = messages.create!(sender_type: "user", body: body)
      events.create!(actor_type: "user", actor_id: user_id, action: "user_replied", data: { message_id: message.id })
      update!(last_message_at: message.created_at)
      if resolved?
        update!(status: :open)
        events.create!(actor_type: "user", actor_id: user_id, action: "status_changed",
                       data: { from: "resolved", to: "open", reason: "user_follow_up" })
      end
      message
    end
  end

  # Where emails about this inquiry are sent.
  def recipient_email
    guest? ? contact_email : user&.email_address
  end

  def first_message
    messages.first
  end

  def status_label
    STATUS_LABELS[status]
  end
end
