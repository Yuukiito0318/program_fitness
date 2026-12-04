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
  STATUS_LABELS = { "draft" => "下書き", "published" => "配信済み" }.freeze

  belongs_to :created_by, class_name: "AdminUser"
  belongs_to :updated_by, class_name: "AdminUser"
  has_many :receipts, class_name: "AnnouncementReceipt", dependent: :delete_all

  enum :status, { draft: "draft", published: "published" }, default: "draft", validate: true

  normalizes :title, with: ->(v) { v.strip }
  normalizes :body, with: ->(v) { v.strip }

  validates :title, presence: true, length: { maximum: TITLE_MAX_LENGTH }
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }

  before_save :record_content_update_after_publish

  scope :visible_to_users, -> { published.where.not(published_at: nil) }

  class AlreadyPublished < StandardError; end

  # draft → published. Raises AlreadyPublished for a second publish (the controller answers 409).
  def publish!(admin)
    with_lock do
      raise AlreadyPublished, "このお知らせはすでに配信済みです。" if published?

      update!(status: :published, published_at: Time.current, updated_by: admin)
    end
  end

  def status_label = STATUS_LABELS[status]

  private
    def record_content_update_after_publish
      return unless published? && !status_changed? && (title_changed? || body_changed?)

      self.content_updated_at = Time.current
    end
end
