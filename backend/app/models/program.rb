# A training program created by a user.
#
# Spec (confirmed): 区分＝パワー/筋肥大/バランス、期間＝1週間〜3ヶ月、分割法は自由、販売価格＝100〜100,000円。
# Sale start / suspend / resume / return to draft are done by the seller (Api::My::ProgramSalesController).
# Versions (販売版) are not implemented: buyers keep the purchase-time snapshot (DemoProgramAccess).
class Program < ApplicationRecord
  CATEGORIES = {
    "power" => "パワー",
    "hypertrophy" => "筋肥大",
    "balance" => "バランス"
  }.freeze

  # Spec: 期間は1週間から3ヶ月。How many weeks count as 3 months is not defined,
  # so the unit is chosen explicitly: weeks (1-12) or months (1-3). Provisional.
  DURATION_UNITS = {
    "week" => { label: "週", range: 1..12 },
    "month" => { label: "ヶ月", range: 1..3 }
  }.freeze

  PRICE_RANGE = 100..100_000

  # Technical limits (not in the spec).
  MAX_DAYS = 14
  TITLE_MAX_LENGTH = 100
  SPLIT_METHOD_MAX_LENGTH = 100
  DESCRIPTION_MAX_LENGTH = 5000
  TEXT_MAX_LENGTH = 1000

  class InvalidTransition < StandardError; end

  # Raised when the sale conditions (S3) are not met. #checks lists each condition.
  class SaleConditionsNotMet < StandardError
    attr_reader :checks

    def initialize(checks)
      @checks = checks
      super("販売開始の条件を満たしていません。")
    end
  end

  # Raised when an operator action has no valid reason. #errors is keyed like validation errors ("reason").
  class ReasonInvalid < StandardError
    attr_reader :errors

    def initialize(message)
      @errors = { "reason" => [ message ] }
      super(message)
    end
  end

  STATUS_LABELS = { "draft" => "下書き", "published" => "販売中", "suspended" => "販売停止中",
                    "admin_suspended" => "運営停止中" }.freeze
  # Same limit as the operator's account suspension reason (assumption).
  ADMIN_REASON_MAX_LENGTH = 1000
  # Statuses shown in the operator product list (drafts are not included).
  ADMIN_LISTED_STATUSES = %w[published suspended admin_suspended].freeze

  belongs_to :user
  has_many :days, -> { order(:position) }, class_name: "ProgramDay",
                                            dependent: :destroy, inverse_of: :program, autosave: true
  has_many :favorites, dependent: :destroy
  # Demo orders of this program (development only). Any order counts as a buyer, including refunded or
  # revoked ones (assumption: protects purchase-time content).
  # Deletion with buyers is refused in Api::My::ProgramsController (content_editable?); the DB nullifies
  # demo_program_accesses.program_id if a program row is ever removed (the snapshot remains).
  has_many :demo_program_accesses # rubocop:disable Rails/HasManyOrHasOneDependent
  has_many :status_events, -> { order(:created_at, :id) }, class_name: "ProgramStatusEvent" # rubocop:disable Rails/HasManyOrHasOneDependent -- removed by the DB cascade

  # draft     : 下書き（作成者だけが見られる。購入者0人なら編集・削除できる）
  # published : 販売中（検索結果・公開詳細に表示。購入できる）
  # suspended : 販売停止中（販売者が停止。検索・公開詳細に出ず購入できない。既存の購入者は閲覧・記録できる）
  # admin_suspended : 運営停止中（運営が理由を記録して停止。検索・公開詳細・購入の対象外。既存の購入者も閲覧・記録できない。
  #                   販売者は何も操作できない。解除すると販売停止中に戻る）
  # Transitions (sellers, from the screens): draft → published (final check, S3) / published → suspended /
  # suspended → published (S6, seller conditions re-checked) / published|suspended → draft (only with 0 buyers, S4).
  # Transitions (operators): published|suspended → admin_suspended (M2) / admin_suspended → suspended (M5).
  enum :status, { draft: "draft", published: "published", suspended: "suspended", admin_suspended: "admin_suspended" },
       default: "draft", validate: true

  # Programs anyone may see in search results. Drafts are excluded here, at the query level.
  scope :publicly_visible, -> { published.where.not(published_at: nil) }

  SEARCH_KEYWORD_MAX_WORDS = 5

  # Search public programs (spec: 販売中プログラムを一覧表示し、検索・絞り込みできる).
  # filters: q, category, duration_unit, duration_min, duration_max, price_min, price_max (already parsed).
  # Sort: newest first (published_at). Popularity / recommendation ordering is not decided in the spec.
  def self.search(filters)
    scope = publicly_visible

    filters[:q].to_s.split(/[[:space:]]+/).reject(&:blank?).first(SEARCH_KEYWORD_MAX_WORDS).each do |word|
      pattern = "%#{sanitize_sql_like(word)}%"
      scope = scope.where(<<~SQL.squish, pattern: pattern)
        programs.title ILIKE :pattern
        OR programs.description ILIKE :pattern
        OR programs.target_audience ILIKE :pattern
        OR programs.split_method ILIKE :pattern
        OR programs.equipment ILIKE :pattern
        OR EXISTS (
          SELECT 1 FROM program_days d
          JOIN program_exercises e ON e.program_day_id = d.id
          WHERE d.program_id = programs.id AND e.name ILIKE :pattern
        )
      SQL
    end

    scope = scope.where(category: filters[:category]) if CATEGORIES.key?(filters[:category])
    if DURATION_UNITS.key?(filters[:duration_unit])
      scope = scope.where(duration_unit: filters[:duration_unit])
      scope = scope.where(duration_value: filters[:duration_min]..) if filters[:duration_min]
      scope = scope.where(duration_value: ..filters[:duration_max]) if filters[:duration_max]
    end
    scope = scope.where(price: filters[:price_min]..) if filters[:price_min]
    scope = scope.where(price: ..filters[:price_max]) if filters[:price_max]

    scope.order(published_at: :desc, id: :desc)
  end

  normalizes :title, :split_method, with: ->(v) { v.strip }
  normalizes :description, :target_audience, :equipment, with: ->(v) { v.strip.presence }
  normalizes :category, :duration_unit, with: ->(v) { v.presence }

  validates :title, presence: true, length: { maximum: TITLE_MAX_LENGTH }
  validates :split_method, length: { maximum: SPLIT_METHOD_MAX_LENGTH }
  validates :description, length: { maximum: DESCRIPTION_MAX_LENGTH }
  validates :target_audience, :equipment, length: { maximum: TEXT_MAX_LENGTH }
  validates :category, inclusion: { in: CATEGORIES.keys }, allow_nil: true
  validates :duration_unit, inclusion: { in: DURATION_UNITS.keys }, allow_nil: true
  validates :duration_value, numericality: { only_integer: true }, allow_nil: true
  validates :price, numericality: { only_integer: true,
                                    greater_than_or_equal_to: PRICE_RANGE.min,
                                    less_than_or_equal_to: PRICE_RANGE.max }, allow_nil: true
  validate :duration_is_complete_and_in_range
  validate :days_within_limit

  # Days that will remain after saving (excludes ones being replaced).
  def active_days
    days.reject(&:marked_for_destruction?)
  end

  # Items still empty, shown in the preview as "販売に向けて未入力の項目".
  # Shown in the preview; the sale cannot start while any item is missing (sale_checks / dev:publish_program).
  def missing_items
    items = []
    items << "プログラムの内容" if description.blank?
    items << "対象者" if target_audience.blank?
    items << "必要な器具" if equipment.blank?
    items << "区分" if category.blank?
    items << "期間" if duration_value.blank? || duration_unit.blank?
    items << "分割法" if split_method.blank?
    items << "販売価格" if price.blank?
    items << "トレーニング日と種目" if active_days.none? { |d| d.active_exercises.any? }
    items
  end

  def status_label
    STATUS_LABELS[status]
  end

  def buyers_count
    demo_program_accesses.count
  end

  def has_buyers?
    demo_program_accesses.exists?
  end

  # Spec / addendum: content cannot change once anyone has bought it (and only drafts are edited).
  def content_editable?
    draft? && !has_buyers?
  end

  # Sale start conditions (S3). include_program: false for resuming (S6 re-checks the seller only).
  # Each check: { key:, label:, met:, message:, fix: "profile" | "editor" | "confirm" | nil }
  def sale_checks(actor, agreed: nil, include_program: true)
    r = actor.seller_requirements
    checks = [
      { key: "owner", label: "作成者本人", met: actor.id == user_id, message: "作成者本人だけが販売できます。", fix: nil },
      { key: "email_verified", label: "メールアドレスの確認", met: actor.email_verified?,
        message: "メールアドレスの確認が済んでいません。", fix: "profile" },
      { key: "age", label: "#{User::SELLER_MIN_AGE}歳以上", met: r[:age][:met],
        message: "販売できるのは#{User::SELLER_MIN_AGE}歳以上の方です。", fix: "profile" },
      { key: "training_years", label: "トレーニング歴#{User::SELLER_MIN_TRAINING_YEARS}年以上", met: r[:training_years][:met],
        message: "販売にはトレーニング歴#{User::SELLER_MIN_TRAINING_YEARS}年以上が必要です。", fix: "profile" },
      { key: "identity_verified", label: "本人確認（デモ）", met: actor.identity_verified?,
        message: "本人確認が済んでいません。", fix: "profile" }
    ]
    if include_program
      missing = missing_items
      checks << { key: "missing_items", label: "必要な項目の入力", met: missing.empty?,
                  message: "未入力の項目があります：#{missing.join('、')}", fix: "editor" }
      checks << { key: "valid", label: "入力内容のチェック（価格・期間など）", met: valid?,
                  message: "入力内容に誤りがあります：#{errors.full_messages.join(' / ')}", fix: "editor" }
      unless agreed.nil?
        checks << { key: "agreed", label: "最終確認への同意", met: agreed == true,
                    message: "最終確認の内容に同意してください。", fix: "confirm" }
      end
    end
    checks.each { |c| c[:message] = nil if c[:met] }
  end

  # draft → published (S3). published_at is set to now (assumption: a new listing after a draft).
  def start_sale!(actor:, agreed:)
    with_lock do
      raise InvalidTransition, "下書きのプログラムだけ販売を開始できます（現在：#{status_label}）。" unless draft?

      checks = sale_checks(actor, agreed: agreed)
      raise SaleConditionsNotMet, checks unless checks.all? { |c| c[:met] }

      change_status!("published", actor, published_at: Time.current)
    end
  end

  # published → suspended (S5). Existing buyers keep their purchase-time content.
  def suspend_sale!(actor:)
    with_lock do
      ensure_owner!(actor)
      raise InvalidTransition, "販売中のプログラムだけ販売停止できます（現在：#{status_label}）。" unless published?

      change_status!("suspended", actor)
    end
  end

  # suspended → published (S6). Same content; the seller conditions are checked again. published_at is kept.
  def resume_sale!(actor:)
    with_lock do
      raise InvalidTransition, "販売停止中のプログラムだけ販売を再開できます（現在：#{status_label}）。" unless suspended?

      checks = sale_checks(actor, include_program: false)
      raise SaleConditionsNotMet, checks unless checks.all? { |c| c[:met] }

      change_status!("published", actor)
    end
  end

  # published | suspended → draft, only with 0 buyers (S4). The row lock is shared with demo order creation,
  # so a purchase and this cannot interleave.
  def return_to_draft!(actor:)
    with_lock do
      ensure_owner!(actor)
      raise InvalidTransition, ADMIN_SUSPENDED_MESSAGE if admin_suspended?
      unless published? || suspended?
        raise InvalidTransition, "販売中・販売停止中のプログラムだけ下書きに戻せます（現在：#{status_label}）。"
      end
      raise InvalidTransition, "購入者がいるため、下書きに戻せません（購入者がいるプログラムは内容を変更できません）。" if has_buyers?

      change_status!("draft", actor, published_at: nil)
    end
  end

  ADMIN_SUSPENDED_MESSAGE = "運営により停止中のため、操作できません。詳しくは運営へお問い合わせください。".freeze

  # 運営停止 (M1, M2): published | suspended → admin_suspended. The reason is required and recorded.
  # Existing buyers can no longer view the program (DemoProgramAccess#recordable?). No refund is made (M4).
  def admin_suspend!(admin:, reason:)
    text = validated_admin_reason(reason, "運営停止の理由")
    with_lock do
      unless published? || suspended?
        raise InvalidTransition, "販売中・販売停止中のプログラムだけ運営停止できます（現在：#{status_label}）。"
      end

      change_status!("admin_suspended", nil, actor_type: "admin", admin_user: admin, reason: text)
    end
  end

  # 解除 (M5): admin_suspended → suspended. Whether to resume the sale is up to the seller.
  def admin_unsuspend!(admin:, reason:)
    text = validated_admin_reason(reason, "解除の理由")
    with_lock do
      raise InvalidTransition, "運営停止中のプログラムだけ解除できます（現在：#{status_label}）。" unless admin_suspended?

      change_status!("suspended", nil, actor_type: "admin", admin_user: admin, reason: text)
    end
  end

  # 退会 (W4): published → suspended when the seller withdraws (UserWithdrawal). Recorded as actor_type "withdrawal".
  # Existing buyers keep their purchase-time content (W5). Other statuses are left as they are (drafts, programs the
  # seller had already suspended, and programs suspended by an operator stay as they are).
  def suspend_for_withdrawal!(admin: nil)
    with_lock do
      return false unless published?

      change_status!("suspended", user, actor_type: "withdrawal", admin_user: admin)
      true
    end
  end

  # The event that put the program into the current operator suspension (reason / time for the seller).
  def current_admin_suspension
    return nil unless admin_suspended?

    status_events.where(to_status: "admin_suspended").reorder(created_at: :desc, id: :desc).first
  end

  # For rails dev:publish_program / dev:unpublish_program (development only).
  def change_status_by_dev_command!(to, **attrs)
    with_lock do
      raise InvalidTransition, ADMIN_SUSPENDED_MESSAGE if admin_suspended?

      change_status!(to, nil, actor_type: "dev_command", **attrs)
    end
  end

  private
    def ensure_owner!(actor)
      raise InvalidTransition, "作成者本人だけが操作できます。" unless actor.id == user_id
    end

    def validated_admin_reason(reason, label)
      text = reason.to_s.strip
      raise ReasonInvalid, "#{label}を入力してください" if text.empty?
      raise ReasonInvalid, "#{label}は#{ADMIN_REASON_MAX_LENGTH}文字以内で入力してください" if text.length > ADMIN_REASON_MAX_LENGTH

      text
    end

    def change_status!(to, actor, actor_type: "seller", admin_user: nil, reason: nil, **attrs)
      from = status
      update_columns(status: to, updated_at: Time.current, **attrs)
      status_events.create!(actor_type: actor_type, user: actor, admin_user: admin_user, reason: reason,
                            from_status: from, to_status: to)
    end

    def duration_is_complete_and_in_range
      return if duration_value.blank? && duration_unit.blank?

      if duration_value.blank?
        errors.add(:duration_value, :blank)
      elsif duration_unit.blank?
        errors.add(:duration_unit, :blank)
      elsif (unit = DURATION_UNITS[duration_unit]) && !unit[:range].cover?(duration_value.to_i)
        errors.add(:duration_value, :out_of_range, min: unit[:range].min, max: unit[:range].max, unit: unit[:label])
      end
    end

    def days_within_limit
      errors.add(:base, :too_many_days, count: MAX_DAYS) if active_days.size > MAX_DAYS
    end
end
