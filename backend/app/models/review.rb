# レビュー（spec 4章 + decisions V1-V8, 2026-12-01）.
#
# - Posting / editing needs a demo order of the author that is viewable (not revoked, not under refund review,
#   not refunded: the existing DemoProgramAccess#viewable? rule) and the posting date (V1) has come.
# - V1: 購入完了日（日本時間）の10日後の 0:00（日本時間）から投稿できる — computed only in .available_at.
# - V4: one shown review per demo order. After the author deletes it, a new one can be posted; after an operator
#   removes it, that order can never get a review again.
# - V6: when the refund completes, the review is hidden (derived from the refund request; data is kept).
# - V7: operators only remove (logical delete) with a required reason. Nothing is physically deleted.
class Review < ApplicationRecord
  class InvalidState < StandardError; end

  BODY_MAX_LENGTH = 700
  RATING_RANGE = 1..5
  WAIT_DAYS = 10
  TIME_ZONE = "Asia/Tokyo"
  PER_PAGE = 20

  STATUS_LABELS = {
    "visible" => "表示中",
    "deleted_by_author" => "本人が削除",
    "removed" => "運営が削除",
    "hidden_refunded" => "返金完了のため非表示"
  }.freeze

  belongs_to :demo_program_access
  belongs_to :program, optional: true
  belongs_to :user
  belongs_to :removed_by, class_name: "AdminUser", optional: true

  normalizes :body, :removal_reason, with: ->(v) { v.to_s.strip }

  # Not deleted by the author and not removed by an operator.
  scope :active, -> { where(deleted_by_author_at: nil, removed_at: nil) }
  scope :on_refunded_orders, -> { where(demo_program_access_id: RefundRequest.refunded.select(:demo_program_access_id)) }
  # Shown publicly (V6: reviews of refunded orders are excluded).
  scope :visible, -> { active.where.not(demo_program_access_id: RefundRequest.refunded.select(:demo_program_access_id)) }
  scope :with_status, ->(status) {
    case status
    when "visible" then visible
    when "hidden_refunded" then active.on_refunded_orders
    when "deleted_by_author" then where.not(deleted_by_author_at: nil).where(removed_at: nil)
    when "removed" then where.not(removed_at: nil)
    else all
    end
  }

  validates :rating, presence: true,
                     numericality: { only_integer: true, greater_than_or_equal_to: RATING_RANGE.min,
                                     less_than_or_equal_to: RATING_RANGE.max, allow_nil: true }
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }
  validates :removal_reason, presence: true, if: :removed_at?

  # V1: the first moment a review can be posted (date-based, Japan time).
  #   e.g. purchased 2026-11-01 23:50 JST → 2026-11-11 00:00 JST.
  def self.available_at(purchased_at)
    zone = ActiveSupport::TimeZone[TIME_ZONE]
    (purchased_at.in_time_zone(zone).to_date + WAIT_DAYS).in_time_zone(zone)
  end

  # Whether the author may post a new review for this demo order now. Returns { ok:, code:, message:, available_at: }.
  def self.posting_state(access, now = Time.current)
    available = available_at(access.purchased_at)
    base = { available_at: available }
    blocked = blocked_by_access(access)
    return base.merge(ok: false, **blocked) if blocked
    if access.reviews.where.not(removed_at: nil).exists?
      return base.merge(ok: false, code: "removed_by_admin", message: "運営により削除されたため、この注文では再投稿できません。")
    end
    if access.reviews.active.exists?
      return base.merge(ok: false, code: "already_reviewed", message: "この注文のレビューは投稿済みです。編集または削除できます。")
    end
    if now < available
      return base.merge(ok: false, code: "not_yet",
                        message: "#{available.month}月#{available.day}日から投稿できます（購入完了から10日後）。")
    end

    base.merge(ok: true, code: nil, message: nil)
  end

  # Viewing rule of the demo order (existing model rules only). nil when the order is viewable.
  def self.blocked_by_access(access)
    return nil if access.viewable?

    if access.revoked_at
      { code: "revoked", message: "閲覧権限が取り消された注文のため、投稿・編集できません。" }
    elsif access.refund_request&.refunded?
      { code: "refunded", message: "返金が完了したため、投稿・編集できません。" }
    elsif access.program_admin_suspended?
      { code: "admin_suspended", message: "運営により公開が停止されたため、投稿・編集できません。" }
    elsif access.view_blocked_by_refund?
      { code: "refund_review", message: "返金審査中のため、投稿・編集できません。" }
    else
      { code: "not_available", message: "この注文ではレビューを投稿できません。" }
    end
  end

  def active?
    deleted_by_author_at.nil? && removed_at.nil?
  end

  def status
    return "removed" if removed_at
    return "deleted_by_author" if deleted_by_author_at
    return "hidden_refunded" if demo_program_access.refund_request&.refunded?

    "visible"
  end

  def status_label
    STATUS_LABELS[status]
  end

  def editable?
    active? && demo_program_access.viewable?
  end

  def edit!(rating:, body:)
    update!(rating: rating, body: body, edited_at: Time.current)
  end

  def delete_by_author!
    update!(deleted_by_author_at: Time.current)
  end

  # V7: operator removal (reason required). Locked so the same review cannot be removed twice.
  def remove_by_admin!(admin:, reason:)
    with_lock do
      raise InvalidState, "このレビューはすでに運営が削除しています（二重に削除することはできません）。" if removed_at
      raise InvalidState, "投稿者が削除済みのレビューは削除できません。" if deleted_by_author_at

      update!(removed_at: Time.current, removed_by: admin, removal_reason: reason)
    end
  end
end
