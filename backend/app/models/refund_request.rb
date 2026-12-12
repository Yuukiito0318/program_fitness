# 返金申請（デモ）— state only. No refund API is called and no money moves.
#
# Flow (spec section 6 + addendum 5章):
#   購入者が購入完了から72時間以内に理由を入力して申請 → seller_reviewing（審査中。閲覧停止）
#   → 販売者が5日以内に運営へ意見・対応申請 → operator_reviewing
#     （期限内に対応がなければ、そのまま運営が直接審査できる = current_status "operator_reviewing"）
#   → 運営が最終判断: 承認 → refunded（返金完了・デモ。閲覧停止を確定） / 却下 → rejected（閲覧を再開）
#   72時間経過後は原則受け付けない。悪質な取引など特別な事情は、運営が例外理由を記録して申請を登録できる。
#
# Every transition runs under a row lock and checks the current state, so the same request cannot be
# processed twice (the second attempt raises InvalidTransition → HTTP 409).
class RefundRequest < ApplicationRecord
  class InvalidTransition < StandardError; end

  # Technical limit (not in the spec; provisional).
  TEXT_MAX_LENGTH = 1000
  # Spec: 販売者は申請を受けてから5日以内. Decided (2026-11-30): 返金申請の時刻から120時間（5×24時間）.
  # The deadline instant itself is still within the window (same as the buyer's 72 hours); one second after
  # it the seller can no longer respond and the operator reviews directly. The rule lives only in
  # .seller_window_open_at / #seller_deadline_passed? below; everything else calls them.
  SELLER_RESPONSE_PERIOD = 120.hours
  DECISIONS = %w[approved rejected].freeze

  STATUS_LABELS = {
    "seller_reviewing" => "販売者確認中",
    "operator_reviewing" => "運営審査中",
    "rejected" => "返金却下",
    "refunded" => "返金完了（デモ）"
  }.freeze

  enum :status, { seller_reviewing: "seller_reviewing", operator_reviewing: "operator_reviewing",
                  rejected: "rejected", refunded: "refunded" }, validate: true

  belongs_to :demo_program_access
  belongs_to :buyer, class_name: "User"
  belongs_to :seller, class_name: "User", optional: true
  belongs_to :exception_by, class_name: "AdminUser", optional: true
  belongs_to :decided_by, class_name: "AdminUser", optional: true
  has_many :events, -> { order(:created_at, :id) }, class_name: "RefundEvent", dependent: :restrict_with_exception

  # 審査中（販売者の確認中・運営の審査中）: the order is held from the seller's payments.
  scope :under_review, -> { where(status: %w[seller_reviewing operator_reviewing]) }
  # Under review or refunded: the buyer cannot view the program (only "rejected" restores viewing).
  scope :blocking_view, -> { where(status: %w[seller_reviewing operator_reviewing refunded]) }
  # SQL form of the same seller-deadline rule: open while seller_deadline_at >= now (the deadline itself included).
  scope :seller_window_open_at, ->(now) { where(seller_deadline_at: now..) }
  scope :seller_window_closed_at, ->(now) { where(seller_deadline_at: ...now) }
  scope :awaiting_seller, ->(now = Time.current) { seller_reviewing.seller_window_open_at(now) }
  # 運営審査中 = seller responded, or the seller deadline passed without a response (direct review).
  scope :awaiting_operator, ->(now = Time.current) {
    where(status: "operator_reviewing").or(where(status: "seller_reviewing").seller_window_closed_at(now))
  }

  normalizes :reason, :exception_reason, :seller_opinion, :decision_reason, with: ->(v) { v.strip }

  validates :reason, presence: true, length: { maximum: TEXT_MAX_LENGTH }
  validates :requested_at, :seller_deadline_at, presence: true
  validates :exception_reason, presence: true, if: :exception?
  validates :exception_reason, length: { maximum: TEXT_MAX_LENGTH }
  validates :seller_opinion, presence: true, if: :seller_responded_at?
  validates :seller_opinion, length: { maximum: TEXT_MAX_LENGTH }
  validates :decision, inclusion: { in: DECISIONS }, if: :decided_at?
  validates :decision_reason, presence: true, if: :decided_at?
  validates :decision_reason, length: { maximum: TEXT_MAX_LENGTH }

  # 購入者による申請（購入完了から72時間以内）。
  def self.submit_by_buyer!(access:, reason:)
    now = Time.current
    access.with_lock do
      ensure_requestable!(access)
      raise InvalidTransition, "返金申請の期限（購入完了から72時間）を過ぎているため、申請できません。" unless access.refund_window_open?(now)

      open_request!(access, now, reason: reason, actor: [ "buyer", access.user_id ], action: "requested")
    end
  end

  # 運営による72時間経過後の例外申請の登録（例外理由は必須）。
  def self.create_exception!(access:, reason:, exception_reason:, admin:)
    now = Time.current
    access.with_lock do
      ensure_requestable!(access)
      if access.refund_window_open?(now)
        raise InvalidTransition, "購入完了から72時間以内の注文です。例外申請は72時間経過後の注文だけ登録できます（期限内は購入者本人が申請します）。"
      end

      open_request!(access, now, reason: reason, actor: [ "admin", admin.id ], action: "exception_registered",
                    exception: true, exception_reason: exception_reason, exception_by: admin)
    end
  end

  def self.ensure_requestable!(access)
    access.reload
    raise InvalidTransition, "この購入はすでに返金申請されています。" if access.refund_request
    raise InvalidTransition, "閲覧権限が取り消された購入のため、申請できません。" unless access.revoked_at.nil?
  end
  private_class_method :ensure_requestable!

  def self.open_request!(access, now, reason:, actor:, action:, **attrs)
    request = create!(demo_program_access: access, buyer_id: access.user_id, seller_id: access.seller_id,
                      status: "seller_reviewing", reason: reason, requested_at: now,
                      seller_deadline_at: now + SELLER_RESPONSE_PERIOD, **attrs)
    request.log!(*actor, action)
    request.log!("system", nil, "viewing_suspended")
    request
  end
  private_class_method :open_request!

  # 状態の表示用: 販売者の期限切れ（未対応）は運営審査中として扱う。
  def current_status(now = Time.current)
    seller_reviewing? && seller_deadline_passed?(now) ? "operator_reviewing" : status
  end

  def current_status_label(now = Time.current)
    STATUS_LABELS[current_status(now)]
  end

  # The deadline instant is still within the window: passed only when now is later than seller_deadline_at.
  def seller_deadline_passed?(now = Time.current)
    now > seller_deadline_at
  end

  # 販売者が対応しないまま期限が過ぎ、運営が直接審査する状態。
  def direct_review?(now = Time.current)
    seller_reviewing? && seller_deadline_passed?(now)
  end

  def seller_can_respond?(now = Time.current)
    seller_reviewing? && !seller_deadline_passed?(now)
  end

  def decidable?(now = Time.current)
    decided_at.nil? && (operator_reviewing? || direct_review?(now))
  end

  def under_review?
    seller_reviewing? || operator_reviewing?
  end

  def blocks_viewing?
    !rejected?
  end

  def within_purchase_window?
    requested_at <= demo_program_access.refund_deadline_at
  end

  # 販売者の意見・対応申請（期限内のみ）。
  def respond_by_seller!(opinion:)
    with_lock do
      now = Time.current
      raise InvalidTransition, "この申請には、すでに意見・対応申請が送信されています。" if seller_responded_at
      raise InvalidTransition, "販売者の対応期限を過ぎているため、送信できません。運営が直接審査します。" unless seller_can_respond?(now)

      update!(seller_opinion: opinion, seller_responded_at: now, status: "operator_reviewing")
      log!("seller", seller_id, "seller_responded")
    end
  end

  # 運営の最終判断。承認 = 返金完了（デモ。実際の返金はしない）、却下 = 閲覧権限の回復。
  def decide!(admin:, decision:, reason:)
    with_lock do
      now = Time.current
      raise InvalidTransition, "この申請はすでに判断済みです（二重に処理することはできません）。" if decided_at
      unless decidable?(now)
        raise InvalidTransition, "販売者の対応期限（#{I18n.l(seller_deadline_at, format: :long)}）までは、販売者の意見・対応申請を待っています。"
      end

      direct = direct_review?(now)
      approved = decision == "approved"
      assign_attributes(decision: decision.to_s, decision_reason: reason, decided_by: admin, decided_at: now,
                        status: approved ? "refunded" : "rejected", refunded_at: approved ? now : nil)
      save!
      log!("system", nil, "operator_direct_review", { seller_deadline_at: seller_deadline_at.iso8601 }) if direct
      log!("admin", admin.id, approved ? "approved" : "rejected", { exception: exception? })
      log!("system", nil, approved ? "refund_completed_demo" : "viewing_restored")
    end
  end

  def log!(actor_type, actor_id, action, data = {})
    events.create!(actor_type: actor_type, actor_id: actor_id, action: action, data: data)
  end
end
