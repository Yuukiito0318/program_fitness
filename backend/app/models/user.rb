class User < ApplicationRecord
  # Seller qualification (spec section 6, confirmed): 18 years or older AND 3+ years of training.
  # Identity verification is also required: a demo (development / test only) stands in for it; the real
  # verification service is not selected yet.
  SELLER_MIN_AGE = 18
  SELLER_MIN_TRAINING_YEARS = 3

  # Technical limits (not defined in the spec; adjust here if needed).
  PASSWORD_MIN_LENGTH = 8
  NICKNAME_MAX_LENGTH = 30
  BIO_MAX_LENGTH = 1000

  EMAIL_VERIFICATION_EXPIRES_IN = 24.hours
  PASSWORD_RESET_EXPIRES_IN = 1.hour

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :programs, dependent: :destroy
  has_many :favorites, dependent: :destroy
  has_many :favorite_programs, through: :favorites, source: :program
  has_many :account_suspensions, -> { order(created_at: :desc) }, dependent: :restrict_with_exception
  has_many :inquiries, dependent: :restrict_with_exception
  # Training logs first: they must be removed before the accesses they refer to.
  has_many :training_logs, dependent: :destroy
  has_many :demo_program_accesses, dependent: :destroy
  # Reports are kept for operators: a user who reported or was reported cannot be physically deleted.
  has_many :reports, foreign_key: :reporter_id, inverse_of: :reporter, dependent: :restrict_with_exception
  has_many :received_reports, class_name: "Report", foreign_key: :reported_user_id, inverse_of: :reported_user,
                              dependent: :restrict_with_exception
  # Reviews are kept (logical deletion only), so a user with reviews cannot be physically deleted.
  has_many :reviews, dependent: :restrict_with_exception
  # Refund requests are transaction records: never deleted with the user.
  has_many :refund_requests, foreign_key: :buyer_id, inverse_of: :buyer, dependent: :restrict_with_exception
  has_many :sales_refund_requests, class_name: "RefundRequest", foreign_key: :seller_id, inverse_of: :seller,
                                   dependent: :nullify
  # プロフィール画像（段階1 1-2）: JPEG / PNG / WebP, up to 2MB, stored as is (no resizing; the screens crop it).
  # Served only through GET /api/avatars/:public_id (random id; no user id, email or original file name in the URL).
  AVATAR_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  AVATAR_MAX_BYTES = 2.megabytes
  has_one_attached :avatar

  # 通知 (N1-N9): the user's own notifications and their read / hidden state of announcements.
  has_many :notifications, dependent: :delete_all
  has_many :announcement_receipts, dependent: :delete_all
  # 4-3 ユーザー情報の変更履歴（項目名と日時だけ）. Deleted with the personal data after the retention period.
  has_many :change_events, -> { order(created_at: :desc, id: :desc) }, class_name: "UserChangeEvent", dependent: :delete_all
  after_update :record_change_event

  # 退会 (withdrawal, W2-W10): see UserWithdrawal (the withdrawal itself) and WithdrawnUserPurge (erasure after the
  # retention period). A withdrawn user cannot log in, reset the password or verify the email; the row is kept so
  # orders, refunds, reviews and reports keep their user. Others see "退会したユーザー" instead of the nickname.
  WITHDRAWN_DISPLAY_NAME = "退会したユーザー".freeze
  # Shown where a withdrawn user's personal data has been erased (operator screens, report snapshots: F1 / F5).
  ERASED_DISPLAY_NAME = "退会したユーザー（個人情報削除済み）".freeze
  WITHDRAWAL_KINDS = { "self" => "本人の退会", "admin" => "運営の退会処理" }.freeze
  belongs_to :withdrawn_by, class_name: "AdminUser", optional: true

  # Users whose account is currently suspended (停止中) / not suspended.
  scope :suspended, -> { where(id: AccountSuspension.in_effect.select(:user_id)) }
  scope :not_suspended, -> { where.not(id: AccountSuspension.in_effect.select(:user_id)) }
  scope :withdrawn, -> { where.not(withdrawn_at: nil) }
  scope :not_withdrawn, -> { where(withdrawn_at: nil) }

  # Retention period of a withdrawn user's personal data and training logs (W7). One setting:
  # config.x.withdrawn_user_retention_period (config/application.rb).
  def self.withdrawn_retention_period
    Rails.application.config.x.withdrawn_user_retention_period
  end

  def withdrawn?
    withdrawn_at.present?
  end

  def personal_data_erased?
    personal_data_erased_at.present?
  end

  # When the personal data is erased (W8): withdrawn_at + the retention period.
  def personal_data_erasable_at
    withdrawn_at && withdrawn_at + self.class.withdrawn_retention_period
  end

  # The name other users see (public program pages, reviews, purchased view): never the nickname of a withdrawn user.
  def display_nickname
    withdrawn? ? WITHDRAWN_DISPLAY_NAME : nickname
  end

  def active_suspension
    account_suspensions.in_effect.first
  end

  def suspended?
    active_suspension.present?
  end

  before_validation(on: :create) { self.public_id ||= self.class.generate_public_id }

  def self.generate_public_id
    loop do
      id = SecureRandom.alphanumeric(16).downcase
      return id unless exists?(public_id: id)
    end
  end

  # 販売者ページ（2-1）: shown only while something is on sale, and never for a withdrawn or suspended user.
  def seller_page_visible?
    !withdrawn? && !suspended? && programs.publicly_visible.exists?
  end

  # The id in the seller page URL (/sellers/:public_id), or nil when the page is not shown.
  def seller_page_id
    seller_page_visible? ? public_id : nil
  end

  # The profile image URL for screens, or nil (no image, or withdrawn: 1-2). The query changes when the image changes.
  def avatar_path
    return nil if withdrawn? || !avatar.attached?

    "/api/avatars/#{public_id}?v=#{avatar.blob.id.to_s(36)}"
  end

  # メールアドレスの変更（1-1）: the link sent to the new address. Valid for EMAIL_VERIFICATION_EXPIRES_IN; tied to the
  # new address, the request time and the current address, so a newer request or the change itself makes it invalid.
  generates_token_for :email_change, expires_in: EMAIL_VERIFICATION_EXPIRES_IN do
    [ unconfirmed_email, email_change_sent_at&.to_i, email_address ]
  end

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :unconfirmed_email, with: ->(e) { e.strip.downcase.presence }
  normalizes :nickname, with: ->(n) { n.strip.presence }
  normalizes :training_started_on, with: ->(d) { d.beginning_of_month }

  # Token embeds the email address: it stops working if the address changes or after it is used.
  generates_token_for :email_verification, expires_in: EMAIL_VERIFICATION_EXPIRES_IN do
    [ email_address, email_verified_at&.to_i ]
  end

  # Token embeds part of the password hash: it stops working once the password is changed.
  generates_token_for :password_reset, expires_in: PASSWORD_RESET_EXPIRES_IN do
    password_salt.last(10)
  end

  validates :email_address, presence: true,
                            length: { maximum: 255 },
                            format: { with: URI::MailTo::EMAIL_REGEXP },
                            uniqueness: true
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true
  validates :nickname, length: { maximum: NICKNAME_MAX_LENGTH }
  validates :bio, length: { maximum: BIO_MAX_LENGTH }
  # Cleared only when a withdrawn user's personal data is erased (W8).
  validates :birth_date, presence: true, unless: :personal_data_erased?
  validates :training_started_on, presence: true, unless: :personal_data_erased?
  validate :birth_date_not_in_future
  validate :training_started_on_is_valid
  validate :identity_verification_demo_only_in_demo_environment
  validates :withdrawal_kind, inclusion: { in: WITHDRAWAL_KINDS.keys }, allow_nil: true

  def email_verified?
    email_verified_at.present?
  end

  def verify_email!
    update!(email_verified_at: Time.current) unless email_verified?
  end

  # Age in full years, calculated from birth_date (spec: 年齢は生年月日から算出する).
  def age(on: Date.current)
    return nil unless birth_date

    years = on.year - birth_date.year
    had_birthday = (on.month > birth_date.month) || (on.month == birth_date.month && on.day >= birth_date.day)
    had_birthday ? years : years - 1
  end

  # Training history in full years, counted from the start month.
  def training_years(on: Date.current)
    return nil unless training_started_on

    months = (on.year - training_started_on.year) * 12 + (on.month - training_started_on.month)
    [ months / 12, 0 ].max
  end

  # 本人確認（デモ, decision S1）: a real identity verification service is not connected. In development / test
  # a user can mark themself "verified (demo)"; only the time is stored (no documents or personal data).
  # Outside development / test it is never considered verified and cannot be saved.
  def self.identity_verification_demo_enabled?
    DemoProgramAccess.enabled_environment?
  end

  def identity_verified?
    self.class.identity_verification_demo_enabled? && identity_verified_demo_at.present?
  end

  def identity_verification_status
    return "not_available" unless self.class.identity_verification_demo_enabled?

    identity_verified_demo_at ? "verified_demo" : "unverified"
  end

  # Seller qualification (and, per the addendum, the purchase condition: self_declared_requirements_met).
  # Selling also needs a verified email (decision S2) and identity verification (demo, S1): ready_to_sell.
  def seller_requirements(on: Date.current)
    age_ok = age(on: on).to_i >= SELLER_MIN_AGE
    training_ok = training_years(on: on).to_i >= SELLER_MIN_TRAINING_YEARS
    {
      age: { required: SELLER_MIN_AGE, met: age_ok },
      training_years: { required: SELLER_MIN_TRAINING_YEARS, met: training_ok },
      email_verified: { met: email_verified? },
      identity_verification: {
        status: identity_verification_status,
        verified_at: identity_verified? ? identity_verified_demo_at.iso8601 : nil,
        demo_available: self.class.identity_verification_demo_enabled?
      },
      self_declared_requirements_met: age_ok && training_ok,
      ready_to_sell: age_ok && training_ok && email_verified? && identity_verified?
    }
  end

  private
    def identity_verification_demo_only_in_demo_environment
      return unless identity_verified_demo_at_changed? && identity_verified_demo_at.present?
      return if self.class.identity_verification_demo_enabled?

      errors.add(:base, "本人確認（デモ）は開発環境でのみ記録できます")
    end

    def birth_date_not_in_future
      return unless birth_date

      errors.add(:birth_date, :in_future) if birth_date > Date.current
    end

    def training_started_on_is_valid
      return unless training_started_on

      if training_started_on > Date.current
        errors.add(:training_started_on, :in_future)
      elsif birth_date && training_started_on < birth_date.beginning_of_month
        errors.add(:training_started_on, :before_birth)
      end
    end

    # 4-3: which tracked items changed (names only, never the values)
    def record_change_event
      UserChangeEvent.record!(self, saved_changes.keys & UserChangeEvent::TRACKED_COLUMNS)
    end
end
