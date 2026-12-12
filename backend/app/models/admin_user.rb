# Operator account for the admin screens (/admin). Separate from User on purpose.
#
# Created by an invitation from an operator with operator_management_access (A2: the invitee sets their own password
# from a time-limited link), or with `rails admin:create` on the server. There is no public sign-up.
#
# Permissions (policy: personal information and normal operations are separate) — PERMISSIONS below:
# - every enabled operator : user list / detail without personal information, dashboard, news / announcements
# - personal_info_access   : see and search email address / birth date
# - user_management_access : suspend / unsuspend / withdraw user accounts
# - news_management_access : create / edit / publish / unpublish news (viewing news is open to every operator)
# - inquiry_management_access : reply / change status / assign / add notes to inquiries (viewing is open to every operator)
# - refund_view_access     : view refund requests (list / detail)
# - refund_decision_access : final decision (approve / reject) and registering 72h-exception requests (implies viewing)
# - csv_export_access      : export the operator lists as CSV (4-1; personal columns only with personal_info_access too)
# - payout_management_access : record payments to sellers (demo; viewing is open to every operator)
# - operator_management_access : invite operators, change permissions, disable / enable, read the audit log (A1)
# Permissions are changed on the operator screens (/admin/operators) or with `rails admin:permissions`.
#
# States: invited (password not set yet: cannot log in) / active / disabled (cannot log in; sessions are refused).
# Operators are never deleted (A4).
class AdminUser < ApplicationRecord
  PASSWORD_MIN_LENGTH = 12
  # 招待のリンクの有効期限（A2）。仕様で決まっていないため仮に24時間（README: 要確認）。The single setting.
  INVITATION_EXPIRES_IN = 24.hours
  DISABLED_REASON_MAX_LENGTH = 1000
  PER_PAGE = 20

  # column => label and description, in the order shown on the screens (A1). The screens read these from the API.
  PERMISSIONS = {
    "personal_info_access" => { label: "個人情報の閲覧", description: "ユーザーのメールアドレス・生年月日を表示・検索できます。" },
    "user_management_access" => { label: "ユーザー運営操作", description: "ユーザーのアカウント停止・停止解除・退会処理ができます。" },
    "news_management_access" => { label: "ニュース管理", description: "ニュースの作成・編集・公開・非公開ができます（閲覧は全員）。" },
    "inquiry_management_access" => { label: "問い合わせ管理", description: "問い合わせへの返信・対応状況・担当者・内部メモを変更できます（閲覧は全員）。" },
    "refund_view_access" => { label: "返金申請の閲覧", description: "返金申請の一覧・詳細を見られます。" },
    "refund_decision_access" => { label: "返金申請の判断", description: "返金申請の承認・却下と、72時間経過後の例外申請の登録ができます（閲覧も含む）。" },
    "csv_export_access" => { label: "CSV出力", description: "運営画面の一覧（ユーザー・商品・購入・販売履歴・返金審査・レビュー・通報・問い合わせ・決済・売上・支払い）を、今の絞り込みの条件のままCSVで出力できます。メールアドレスなどの個人情報の列は、個人情報の閲覧の権限もあるときだけ含みます。" },
    "payout_management_access" => { label: "支払いの記録（デモ）", description: "販売者への支払いを「支払済み（デモ）」として記録できます（閲覧は全員）。" },
    "operator_management_access" => { label: "運営者管理", description: "運営者の招待・権限の変更・無効化・有効化と、運営操作履歴の閲覧ができます。" }
  }.freeze

  has_secure_password
  has_many :admin_sessions, dependent: :destroy
  has_many :audit_logs, class_name: "AdminAuditLog", dependent: :restrict_with_exception
  belongs_to :invited_by, class_name: "AdminUser", optional: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :name, with: ->(n) { n.strip }

  validates :email_address, presence: true, uniqueness: true,
                            format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: 255 }
  validates :name, presence: true, length: { maximum: 50 }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true

  # Accounts made with a password on the server (rails admin:create, seeds) can log in at once; only invitations
  # (invitation_sent_at set) wait for the invitee to set their own password.
  before_create { self.password_set_at ||= Time.current if invitation_sent_at.nil? }

  scope :enabled, -> { where(disabled_at: nil) }
  scope :activated, -> { where.not(password_set_at: nil) }
  # Operators who can actually log in and manage operators (A6 counts these).
  scope :active_managers, -> { enabled.activated.where(operator_management_access: true) }

  # The invitation link (A2): valid for INVITATION_EXPIRES_IN, and only while invitation_sent_at and the password are
  # unchanged — re-sending the invitation or setting the password makes every earlier link invalid (one use).
  generates_token_for :invitation, expires_in: INVITATION_EXPIRES_IN do
    [ invitation_sent_at&.to_i, password_salt.last(10) ]
  end

  # Password reset link (P2), sent by an operator manager: the same kind of token as the invitation and the same expiry
  # (INVITATION_EXPIRES_IN). Re-sending (a new password_reset_sent_at) or setting the password makes earlier links invalid.
  generates_token_for :password_reset, expires_in: INVITATION_EXPIRES_IN do
    [ password_reset_sent_at&.to_i, password_salt.last(10) ]
  end

  # P3: who cannot get a password-reset email, and why (checked on the server).
  def password_reset_blockers(actor:)
    return [ "自分自身には送れません。パスワードの変更から変更してください。" ] if actor.id == id
    return [ "無効になっている運営者には送れません。" ] unless enabled?
    return [ "招待中（パスワード未設定）の運営者には送れません。招待の再送を使ってください。" ] if invited?

    []
  end

  def start_password_reset!
    update!(password_reset_sent_at: Time.current)
  end

  # Setting a new password from the reset link (P2). Logs out every session (P5).
  def reset_password!(password:, password_confirmation:)
    self.password = password
    self.password_confirmation = password_confirmation
    errors.add(:password, :blank) if password.blank?
    return false if errors.any? || !valid?

    transaction do
      save!
      admin_sessions.delete_all
    end
    true
  end

  def enabled?
    disabled_at.nil?
  end

  def password_set?
    password_set_at.present?
  end

  def invited?
    !password_set?
  end

  # Only operators who set their password and are not disabled can log in.
  def can_log_in?
    enabled? && password_set?
  end

  def status
    return "disabled" unless enabled?

    password_set? ? "active" : "invited"
  end

  def can_view_refunds?
    refund_view_access? || refund_decision_access?
  end

  def permissions
    PERMISSIONS.keys.index_with { |column| self[column] }
  end

  # Invitation (A2): an account with an unusable random password; the invitee sets their own from the link.
  def self.invite!(name:, email_address:, permissions:, invited_by:)
    random = SecureRandom.base58(40)
    create!(name: name, email_address: email_address, password: random, password_confirmation: random,
            invited_by: invited_by, invitation_sent_at: Time.current, **permissions.slice(*PERMISSIONS.keys).symbolize_keys)
  end

  # Re-send: a new invitation time, so the previous link stops working.
  def renew_invitation!
    update!(invitation_sent_at: Time.current)
  end

  # Setting the password from the invitation link. The new password changes the salt, so the link is used up.
  def accept_invitation!(password:, password_confirmation:)
    self.password = password
    self.password_confirmation = password_confirmation
    errors.add(:password, :blank) if password.blank?
    return false if errors.any? || !valid?

    self.password_set_at = Time.current
    save
  end

  # A5 / A6, checked on the server for every change. actor = the operator making the change.
  #   remove_management: the change takes operator_management_access away from this operator
  #   disable: the change disables this operator
  def management_blockers(actor:, remove_management: false, disable: false)
    blockers = []
    if actor.id == id
      blockers << "自分自身の運営者管理の権限は外せません。" if remove_management
      blockers << "自分自身を無効にすることはできません。" if disable
    end
    if (remove_management || disable) && last_active_manager?
      blockers << "有効で運営者管理の権限を持つ運営者が1人だけのため、この運営者の#{disable ? '無効化' : '運営者管理の権限の変更'}はできません。"
    end
    blockers.uniq
  end

  def last_active_manager?
    operator_management_access? && can_log_in? && AdminUser.active_managers.where.not(id: id).none?
  end
end
