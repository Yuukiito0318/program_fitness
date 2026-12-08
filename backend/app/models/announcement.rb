# 運営からのお知らせ (N5-N8): written by operators and shown in every user's notification list once published.
#
# - draft → published (配信). Drafts are never shown to users. No unpublishing / deletion / scheduling / targeting
#   (not decided; README).
# - One row for everyone (never copied per user). Each user's read / hidden state is in AnnouncementReceipt, created
#   only when the user opens or hides it.
# - Published announcements can still be edited (N7): users see the latest text; content_updated_at is set when the
#   title or body change after publishing (shown as 「更新：日時」). Editing never changes read / unread (assumption).
# - Users who register later see every published announcement too (N8).
class Announcement < ApplicationRecord
  TITLE_MAX_LENGTH = 100   # technical limits (not in the spec), same as news
  BODY_MAX_LENGTH = 10_000
  PER_PAGE = 20
  STATUS_LABELS = { "draft" => "下書き", "published" => "配信済み", "retracted" => "取り消し済み" }.freeze
  RETRACTION_REASON_MAX_LENGTH = 1000

  belongs_to :created_by, class_name: "AdminUser"
  belongs_to :updated_by, class_name: "AdminUser"
  belongs_to :retracted_by, class_name: "AdminUser", optional: true
  has_many :receipts, class_name: "AnnouncementReceipt", dependent: :delete_all

  # retracted (配信取り消し, P7): gone from every user's list and unread count (they show published only); kept for
  # operators with who / when / why; cannot be edited or published again (to send it again, write a new one).
  enum :status, { draft: "draft", published: "published", retracted: "retracted" }, default: "draft", validate: true

  normalizes :title, with: ->(v) { v.strip }
  normalizes :body, with: ->(v) { v.strip }

  validates :title, presence: true, length: { maximum: TITLE_MAX_LENGTH }
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }

  before_save :record_content_update_after_publish

  scope :visible_to_users, -> { published.where.not(published_at: nil) }

  class AlreadyPublished < StandardError; end
  class InvalidTransition < StandardError; end

  # draft → published. Raises AlreadyPublished for a second publish (the controller answers 409); a retracted
  # announcement cannot be published again either.
  def publish!(admin)
    with_lock do
      raise AlreadyPublished, "このお知らせはすでに配信済みです。" if published?
      raise InvalidTransition, "配信を取り消したお知らせは、もう一度配信できません。新しく作成してください。" if retracted?

      update!(status: :published, published_at: Time.current, updated_by: admin)
    end
  end

  # published → retracted (P7). The reason is required. Raises InvalidTransition otherwise (409).
  def retract!(admin:, reason:)
    text = reason.to_s.strip
    if text.empty?
      errors.add(:retraction_reason, "を入力してください")
      raise ActiveRecord::RecordInvalid, self
    end
    if text.length > RETRACTION_REASON_MAX_LENGTH
      errors.add(:retraction_reason, "は#{RETRACTION_REASON_MAX_LENGTH}文字以内で入力してください")
      raise ActiveRecord::RecordInvalid, self
    end

    with_lock do
      raise InvalidTransition, "このお知らせはすでに配信を取り消しています。" if retracted?
      raise InvalidTransition, "配信済みのお知らせだけ、配信を取り消せます。" unless published?

      update!(status: :retracted, retracted_at: Time.current, retracted_by: admin, retraction_reason: text, updated_by: admin)
    end
  end

  def status_label = STATUS_LABELS[status]

  private
    def record_content_update_after_publish
      return unless published? && !status_changed? && (title_changed? || body_changed?)

      self.content_updated_at = Time.current
    end
end
