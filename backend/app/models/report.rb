# 通報 (spec 4章・5章 + decisions R1-R8).
#
# - Only logged-in users report (R1). Not their own program / review / themselves.
# - Targets (R2): a program on sale or one the reporter bought and can view; a shown review; a user, found
#   from a clue (the seller of a program on sale / the author of a shown review) — no user id is exposed (R5).
# - Reason (R3): category + required detail (1000 chars); source URL only for copyright reports (http/https).
# - R4: one open / in-progress report per reporter and target (also a DB partial unique index).
# - R6: open → in_progress → resolved / no_action (note required for the last two). No going back.
# - Reporting never changes the target (no automatic deletion / suspension).
class Report < ApplicationRecord
  class NotReportable < StandardError
    attr_reader :status

    def initialize(message, status: :not_found)
      @status = status
      super(message)
    end
  end

  class InvalidTransition < StandardError; end

  # The operator's note is missing / too long. #errors is keyed like validation errors ("note").
  class NoteInvalid < StandardError
    attr_reader :errors

    def initialize(message)
      @errors = { "note" => [ message ] }
      super(message)
    end
  end

  DETAIL_MAX_LENGTH = 1000
  URL_MAX_LENGTH = 500
  NOTE_MAX_LENGTH = 1000
  PER_PAGE = 20

  REASON_CATEGORIES = {
    "inappropriate" => "不適切な内容",
    "dangerous" => "危険なトレーニング内容",
    "misleading" => "虚偽・誤解を招く内容",
    "copyright" => "無断転載・著作権の侵害",
    "harassment" => "嫌がらせ・誹謗中傷",
    "spam" => "スパム・宣伝",
    "other" => "その他"
  }.freeze

  TARGET_KINDS = { "program" => "プログラム", "review" => "レビュー", "user" => "ユーザー" }.freeze
  CONTEXTS = { "program_seller" => "プログラムの販売者", "review_author" => "レビューの投稿者" }.freeze

  STATUS_LABELS = { "open" => "未対応", "in_progress" => "対応中", "resolved" => "対応済み", "no_action" => "対応不要" }.freeze
  # R7: what the reporter sees (no detail of the outcome).
  REPORTER_STATUS_LABELS = { "open" => "受付済み", "in_progress" => "対応中", "resolved" => "対応を終えました",
                             "no_action" => "対応を終えました" }.freeze
  TRANSITIONS = { "open" => %w[in_progress], "in_progress" => %w[resolved no_action] }.freeze
  NOTE_REQUIRED = %w[resolved no_action].freeze

  enum :status, { open: "open", in_progress: "in_progress", resolved: "resolved", no_action: "no_action" }, validate: true

  belongs_to :reporter, class_name: "User"
  belongs_to :reported_user, class_name: "User"
  belongs_to :program, optional: true
  belongs_to :review, optional: true
  has_many :events, -> { order(:created_at, :id) }, class_name: "ReportEvent", dependent: :restrict_with_exception

  scope :active, -> { where(status: %w[open in_progress]) }

  normalizes :detail, with: ->(v) { v.to_s.strip }
  normalizes :source_url, with: ->(v) { v.to_s.strip.presence }

  validates :target_kind, inclusion: { in: TARGET_KINDS.keys }
  validates :reason_category, inclusion: { in: REASON_CATEGORIES.keys, message: "を選んでください" }
  validates :detail, presence: true, length: { maximum: DETAIL_MAX_LENGTH }
  validate :source_url_rules

  # Builds an unsaved report after checking the target on the server (raises NotReportable).
  # params: target_kind, program_id, review_id, context
  def self.build_for(reporter, params)
    kind = params[:target_kind].to_s
    case kind
    when "program" then build_program_report(reporter, Program.find_by(id: params[:program_id]))
    when "review" then build_review_report(reporter, Review.find_by(id: params[:review_id]))
    when "user" then build_user_report(reporter, params)
    else raise NotReportable.new("通報の対象を選んでください。", status: :unprocessable_content)
    end
  end

  def self.build_program_report(reporter, program)
    raise NotReportable, "通報できるプログラムが見つかりません。" unless program && program_reportable?(reporter, program)
    raise NotReportable.new("自分のプログラムは通報できません。", status: :forbidden) if program.user_id == reporter.id

    new(reporter: reporter, target_kind: "program", target_key: "program:#{program.id}", program: program,
        reported_user_id: program.user_id, snapshot: program_snapshot(program))
  end

  # On sale, or bought by the reporter and viewable (e.g. reporting reposting from the purchased view).
  def self.program_reportable?(reporter, program)
    return true if program.published? && program.published_at
    reporter.demo_program_accesses.where(program_id: program.id).any?(&:viewable?)
  end

  def self.build_review_report(reporter, review)
    raise NotReportable, "通報できるレビューが見つかりません。" unless review && Review.visible.exists?(review.id)
    raise NotReportable.new("自分のレビューは通報できません。", status: :forbidden) if review.user_id == reporter.id

    new(reporter: reporter, target_kind: "review", target_key: "review:#{review.id}", review: review,
        program_id: review.program_id, reported_user_id: review.user_id, snapshot: review_snapshot(review))
  end

  # R5: the reported user is decided on the server from the clue.
  def self.build_user_report(reporter, params)
    case params[:context].to_s
    when "program_seller"
      program = Program.publicly_visible.find_by(id: params[:program_id])
      raise NotReportable, "通報できる販売者が見つかりません。" unless program

      user = program.user
      attrs = { program: program }
      clue = "プログラム「#{program.title}」の販売者"
    when "review_author"
      review = Review.visible.find_by(id: params[:review_id])
      raise NotReportable, "通報できる投稿者が見つかりません。" unless review

      user = review.user
      attrs = { review: review, program_id: review.program_id }
      clue = "レビュー（No.#{review.id}）の投稿者"
    else
      raise NotReportable.new("通報するユーザーの手がかりを選んでください。", status: :unprocessable_content)
    end
    raise NotReportable.new("自分自身は通報できません。", status: :forbidden) if user.id == reporter.id
    # F6: a withdrawn user can no longer be reported as a user (the account cannot be used any more). Their review
    # or program itself can still be reported.
    if user.withdrawn?
      raise NotReportable.new("このユーザーは退会しているため、ユーザーとしては通報できません。レビューやプログラムへの通報はできます。",
                              status: :unprocessable_content)
    end

    new(reporter: reporter, target_kind: "user", target_key: "user:#{user.id}", context: params[:context].to_s,
        reported_user: user, snapshot: { "nickname" => user.nickname, "bio" => user.bio, "clue" => clue }, **attrs)
  end

  def self.program_snapshot(program)
    { "title" => program.title, "status" => program.status, "price" => program.price, "category" => program.category,
      "description" => program.description, "seller_nickname" => program.user.nickname }
  end

  def self.review_snapshot(review)
    { "rating" => review.rating, "body" => review.body, "author_nickname" => review.user.nickname,
      "program_title" => review.demo_program_access.title, "edited" => review.edited_at.present? }
  end

  private_class_method :build_program_report, :build_review_report, :build_user_report

  # R6: status change by an operator under a row lock (rejects invalid / repeated changes).
  def change_status!(admin:, to:, note:)
    text = note.to_s.strip
    with_lock do
      unless TRANSITIONS.fetch(status, []).include?(to)
        raise InvalidTransition, "「#{STATUS_LABELS[status]}」から「#{STATUS_LABELS[to] || to}」には変更できません。"
      end
      raise NoteInvalid, "対応内容のメモを入力してください" if NOTE_REQUIRED.include?(to) && text.empty?
      raise NoteInvalid, "対応内容のメモは#{NOTE_MAX_LENGTH}文字以内で入力してください" if text.length > NOTE_MAX_LENGTH

      from = status
      update!(status: to)
      events.create!(admin_user: admin, from_status: from, to_status: to, note: text.presence)
    end
  end

  def status_label = STATUS_LABELS[status]
  def reporter_status_label = REPORTER_STATUS_LABELS[status]
  def reason_label = REASON_CATEGORIES[reason_category]

  private
    def source_url_rules
      return if source_url.blank?

      if reason_category != "copyright"
        errors.add(:source_url, "は「無断転載・著作権の侵害」のときだけ入力できます")
      elsif source_url.length > URL_MAX_LENGTH
        errors.add(:source_url, "は#{URL_MAX_LENGTH}文字以内で入力してください")
      elsif !http_url?(source_url)
        errors.add(:source_url, "は http:// または https:// で始まる URL を入力してください")
      end
    end

    def http_url?(value)
      uri = URI.parse(value)
      uri.is_a?(URI::HTTP) && uri.host.present?
    rescue URI::InvalidURIError
      false
    end
end
