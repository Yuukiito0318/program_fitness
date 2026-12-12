# 運営からのお知らせ (N5-N8): written by operators and shown in every user's notification list once published.
#
# - draft → published (配信). Drafts are never shown to users.
# - 4-5 対象と期間: audience = all（全員）/ buyers（購入したことがある人＝デモ注文あり）/ sellers（販売を始めたことがある人）,
#   starts_at（配信開始・予約）/ ends_at（配信終了）. Both are judged when the list is shown (Announcement.visible_to), so
#   scheduled announcements appear by themselves at their start time without a job (no Solid Queue), and ended ones
#   leave the list and the unread count. Both empty = shown from publishing on, as before.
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
  AUDIENCE_LABELS = { "all" => "全員", "buyers" => "購入したことがある人", "sellers" => "販売を始めたことがある人" }.freeze
  # The status operators see in the list (4-5): 下書き・予約中・配信中・終了・取り消し済み
  DELIVERY_STATUS_LABELS = { "draft" => "下書き", "scheduled" => "予約中", "delivering" => "配信中", "ended" => "終了",
                             "retracted" => "取り消し済み" }.freeze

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
  validates :audience, inclusion: { in: AUDIENCE_LABELS.keys }
  validate :ends_after_start

  before_save :record_content_update_after_publish

  # Published and within the period at `at` (any audience).
  scope :visible_to_users, lambda { |at = Time.current|
    published.where.not(published_at: nil)
             .where("announcements.starts_at IS NULL OR announcements.starts_at <= ?", at)
             .where("announcements.ends_at IS NULL OR announcements.ends_at > ?", at)
  }

  # What this user sees now (4-5): published, within the period, and the user is in the audience. Judged at display
  # time from the user's current data (a user who buys later also sees a 購入したことがある人 announcement).
  #   buyers  : the user has a demo order (refunded ones too)
  #   sellers : one of the user's programs has started a sale (published_at, or a 'published' status event, so a program
  #             returned to draft still counts). A deleted program no longer counts (assumption).
  scope :visible_to, lambda { |user, at = Time.current|
    uid = user.id.to_i
    visible_to_users(at).where(<<~SQL.squish)
      announcements.audience = 'all'
      OR (announcements.audience = 'buyers' AND EXISTS (SELECT 1 FROM demo_program_accesses d WHERE d.user_id = #{uid}))
      OR (announcements.audience = 'sellers' AND EXISTS (
            SELECT 1 FROM programs p WHERE p.user_id = #{uid} AND (p.published_at IS NOT NULL OR EXISTS (
              SELECT 1 FROM program_status_events e WHERE e.program_id = p.id AND e.to_status = 'published'))))
    SQL
  }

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

  def audience_label = AUDIENCE_LABELS[audience]

  def delivery_status(at = Time.current)
    return status unless published?
    return "scheduled" if starts_at && starts_at > at
    return "ended" if ends_at && ends_at <= at

    "delivering"
  end

  def delivery_status_label(at = Time.current) = DELIVERY_STATUS_LABELS[delivery_status(at)]

  # The time shown to users and used for the order of the list: the start time for a scheduled one, else publishing.
  def delivered_at
    [ published_at, starts_at ].compact.max
  end

  private
    def ends_after_start
      return unless starts_at && ends_at && ends_at <= starts_at

      errors.add(:ends_at, "は配信開始日時より後にしてください")
    end

    def record_content_update_after_publish
      return unless published? && !status_changed? && (title_changed? || body_changed?)

      self.content_updated_at = Time.current
    end
end
