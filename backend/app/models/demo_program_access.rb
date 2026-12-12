# 開発用デモアクセス — a development-only stand-in for "purchased program with valid viewing access"
# (a demo order). Used by the training log and the refund request demo.
#
# Real purchases and payments are NOT implemented, so this is NOT purchase data and must never be treated as
# a real paid purchase. No payment is made, and there is no card, bank account, or checkout information:
# payment_method is only a display label ("card" / "konbini").
#
# Production safety (three layers):
#   1. Rows are created only by the checkout demo (POST /api/my/demo_orders: 404 outside development / test) and
#      `rails dev:grant_program_access` (aborts outside development).
#   2. Creating a row fails validation outside development/test.
#   3. `usable` / `listable` return nothing outside development/test, so stray rows never grant access.
#
# snapshot: program content at purchase time. Training logs and the purchased-program view use it, so later
# edits or deletion of the program never change the purchased content (spec: 購入時点の内容を保持).
#
# Viewing access (spec): blocked while a refund request is under review and after a refund is completed;
# restored when the refund request is rejected (see RefundRequest#blocks_viewing?).
class DemoProgramAccess < ApplicationRecord
  # Spec (confirmed): 購入者は購入完了から72時間以内に返金申請できる（購入完了時刻から計算）。
  REFUND_WINDOW = 72.hours
  PAYMENT_METHODS = { "card" => "クレジットカード（デモ）", "konbini" => "コンビニ決済（デモ）" }.freeze
  # Provisional rule (docs 追補 4章): konbini only for programs priced 1,000 JPY or more. Must equal
  # DEMO_KONBINI_MIN_PRICE in frontend/src/demo/checkout/demoValidation.ts (checked by a test).
  KONBINI_MIN_PRICE = 1000
  # 運営手数料（追補 4章・確定）: 販売価格の8%（1円未満切り捨て）、残りが販売者の売上分（決済手数料を差し引く前。決済手数料は未確定）。
  PLATFORM_FEE_PERCENT = 8
  # 販売者への支払いの状態（デモ）. "refunded": the refund was completed, so nothing is paid (the seller's share is 0).
  PAYOUT_STATUS_LABELS = { "unpaid" => "未払い", "held" => "保留（返金審査中）", "refunded" => "返金完了（支払いなし）",
                           "paid" => "支払済み（デモ）" }.freeze

  belongs_to :user
  belongs_to :program, optional: true # nil after the program is deleted; the snapshot remains
  belongs_to :seller, class_name: "User", optional: true # program owner at purchase time
  has_many :training_logs, dependent: :restrict_with_exception
  has_one :refund_request, dependent: :restrict_with_exception
  has_one :payout_item, dependent: :restrict_with_exception
  has_many :reviews, dependent: :restrict_with_exception

  scope :active, -> { where(revoked_at: nil) }
  scope :without_blocking_refund, -> { where.not(id: RefundRequest.blocking_view.select(:demo_program_access_id)) }
  # Programs suspended by an operator block viewing (M3). Orders whose program was deleted stay viewable.
  scope :without_admin_suspended_program, -> {
    where("demo_program_accesses.program_id IS NULL OR demo_program_accesses.program_id NOT IN (?)",
          Program.admin_suspended.select(:id))
  }
  # Accesses that allow viewing and recording (same rule as #recordable?). Always empty outside development/test.
  scope :usable, -> { enabled_environment? ? active.without_blocking_refund.without_admin_suspended_program : none }
  # Demo purchases shown in the purchase history. Always empty outside development/test.
  scope :listable, -> { enabled_environment? ? all : none }

  # SQL form of #payout_status (the four do not overlap).
  scope :payout_paid, -> { where(id: PayoutItem.select(:demo_program_access_id)) }
  scope :payout_not_paid, -> { where.not(id: PayoutItem.select(:demo_program_access_id)) }
  scope :payout_held, -> { payout_not_paid.where(id: RefundRequest.under_review.select(:demo_program_access_id)) }
  scope :payout_refunded, -> { payout_not_paid.where(id: RefundRequest.refunded.select(:demo_program_access_id)) }
  scope :payout_unpaid, -> {
    payout_not_paid.where.not(id: RefundRequest.where.not(status: "rejected").select(:demo_program_access_id))
  }

  validates :snapshot, :granted_at, :purchased_at, :order_number, presence: true
  validates :payment_method, inclusion: { in: PAYMENT_METHODS.keys }
  validate :only_in_enabled_environment, on: :create

  def self.enabled_environment?
    Rails.env.development? || Rails.env.test?
  end

  def self.grant!(user:, program:, payment_method: "card", purchased_at: Time.current)
    create!(user: user, program: program, seller: program.user, price: program.price,
            payment_method: payment_method, purchased_at: purchased_at, granted_at: Time.current,
            order_number: generate_order_number(purchased_at), snapshot: snapshot_of(program))
  end

  # Same look as the checkout demo ("DEMO-YYYYMMDD-XXXX"), so it can never be mistaken for a real order.
  def self.generate_order_number(time)
    loop do
      number = "DEMO-#{time.strftime('%Y%m%d')}-#{SecureRandom.alphanumeric(6).upcase}"
      return number unless exists?(order_number: number)
    end
  end

  # Exercise keys ("d1e2" = day 1, exercise 2) are stable inside one snapshot.
  def self.snapshot_of(program)
    {
      "program_id" => program.id,
      "title" => program.title,
      # Added 2026-12-12 (D1): snapshots taken earlier have no genre and are treated as 筋トレ (#genre).
      "genre" => program.genre,
      "category" => program.category,
      # Added 2026-11-30 for the operator order view; accesses granted earlier do not have these keys.
      "duration_value" => program.duration_value,
      "duration_unit" => program.duration_unit,
      "split_method" => program.split_method,
      "days" => program.days.map.with_index(1) do |day, i|
        {
          "name" => day.name,
          "note" => day.note,
          "meal_note" => day.meal_note, # D3 (absent in older snapshots)
          "exercises" => day.exercises.map.with_index(1) do |ex, j|
            { "key" => "d#{i}e#{j}", "name" => ex.name, "sets" => ex.sets, "reps" => ex.reps,
              "weight" => ex.weight, "rest" => ex.rest, "note" => ex.note,
              "duration_minutes" => ex.duration_minutes, "distance_km" => ex.distance_km&.to_f }
          end
        }
      end
    }
  end

  # Viewing the purchased content, recording training logs and posting / editing reviews — the single rule
  # used by every buyer-side API: not revoked, no blocking refund, and the program is not suspended by an operator.
  def recordable?
    self.class.enabled_environment? && revoked_at.nil? && !view_blocked_by_refund? && !program_admin_suspended?
  end
  alias_method :viewable?, :recordable?

  # 販売停止（運営。以前の運営停止, M3, 4-4）: existing buyers cannot view. 非公開・公開終了 do not block viewing while the operator suspension lasts (restored on release, M5).
  def program_admin_suspended?
    program.present? && program.admin_suspended?
  end

  def view_blocked_by_refund?
    refund_request.present? && refund_request.blocks_viewing?
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def refunded?
    refund_request.present? && refund_request.refunded?
  end

  # 運営手数料。返金が完了した注文は0（全額返金のため。追補5章）。
  def platform_fee
    refunded? ? 0 : price.to_i * PLATFORM_FEE_PERCENT / 100
  end

  # 販売者の売上分（決済手数料を差し引く前）。返金が完了した注文は0（決定）。
  def seller_share
    refunded? ? 0 : price.to_i - platform_fee
  end

  def payout_status
    return "paid" if payout_item
    return "refunded" if refunded?
    return "held" if refund_request&.under_review?

    "unpaid"
  end

  def payout_status_label
    PAYOUT_STATUS_LABELS[payout_status]
  end

  def refund_deadline_at
    purchased_at + REFUND_WINDOW
  end

  def refund_window_open?(now = Time.current)
    now <= refund_deadline_at
  end

  def payment_method_label
    PAYMENT_METHODS[payment_method]
  end

  def title
    snapshot["title"]
  end

  def days
    Array(snapshot["days"])
  end

  # The genre at purchase time. Snapshots taken before genres existed (no "genre" key) are 筋トレ (decided).
  def genre
    Program::GENRES.key?(snapshot["genre"]) ? snapshot["genre"] : Program::DEFAULT_GENRE
  end

  def genre_label = Program::GENRES[genre]

  def wellness? = Program::WELLNESS_GENRES.include?(genre)

  def snapshot_exercise(key)
    @snapshot_exercises ||= days.flat_map { |d| Array(d["exercises"]) }.index_by { |e| e["key"] }
    @snapshot_exercises[key]
  end

  private
    def only_in_enabled_environment
      errors.add(:base, "開発用デモアクセスは開発環境でのみ作成できます") unless self.class.enabled_environment?
    end
end
