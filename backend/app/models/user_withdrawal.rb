# 退会 (withdrawal): the single place that withdraws a user, used by both the user's own withdrawal
# (Api::My::WithdrawalsController, W2) and the operator's withdrawal (Api::Admin::WithdrawalsController, W10).
#
#   UserWithdrawal.new(user).blockers               # reasons it cannot be done now (W3), [] when it can
#   UserWithdrawal.new(user).call!(kind: "self")
#   UserWithdrawal.new(user).call!(kind: "admin", admin: current_admin, reason: "…")
#
# What happens (decisions W2-W9):
#   - W3: refused while a refund request the user is part of (as buyer or as seller) is under review.
#   - W4: every program on sale is suspended (recorded in program_status_events as "withdrawal").
#   - W2: every login session is deleted; the user can no longer log in (Authentication / SessionsController).
#   - W5/W6: buyers keep their purchased content; reviews stay, shown as "退会したユーザー".
#   - W7: personal data and training logs are kept for User.withdrawn_retention_period, then WithdrawnUserPurge
#     erases them (W8).
# Never: a refund, a refund request, or a change to existing orders (real payments are not implemented either).
class UserWithdrawal
  class NotAllowed < StandardError; end

  REASON_MAX_LENGTH = 1000
  REFUND_UNDER_REVIEW_STATUSES = %w[seller_reviewing operator_reviewing].freeze

  attr_reader :user

  def initialize(user)
    @user = user
  end

  # Refund requests under review that the user is part of, as buyer or as seller (W3).
  def refunds_under_review
    RefundRequest.where(status: REFUND_UNDER_REVIEW_STATUSES)
                 .where("refund_requests.buyer_id = :id OR refund_requests.seller_id = :id", id: user.id)
  end

  # Reasons the withdrawal cannot be done now (empty when it can).
  def blockers
    return [ "すでに退会しています。" ] if user.withdrawn?

    requests = refunds_under_review.to_a
    as_buyer = requests.count { |r| r.buyer_id == user.id }
    as_seller = requests.count { |r| r.seller_id == user.id }
    list = []
    list << "購入したプログラムの返金申請が審査中です（#{as_buyer}件）。審査が終わるまで退会できません。" if as_buyer.positive?
    list << "販売したプログラムへの返金申請が審査中です（#{as_seller}件）。審査が終わるまで退会できません。" if as_seller.positive?
    list
  end

  # Programs that will be suspended by the withdrawal (W4), for the explanation screen.
  def programs_to_suspend
    user.programs.published.order(:id)
  end

  # Returns the titles of the programs that were suspended.
  def call!(kind:, admin: nil, reason: nil)
    raise ArgumentError, "unknown withdrawal kind: #{kind}" unless User::WITHDRAWAL_KINDS.key?(kind)

    text = reason.to_s.strip
    if kind == "admin"
      raise ArgumentError, "admin is required" unless admin
      raise NotAllowed, "退会処理の理由を入力してください" if text.empty?
      raise NotAllowed, "退会処理の理由は#{REASON_MAX_LENGTH}文字以内で入力してください" if text.length > REASON_MAX_LENGTH
    end

    suspended_titles = []
    ActiveRecord::Base.transaction do
      # The row lock makes two withdrawals of the same user (e.g. the user and an operator) run one after the other.
      user.lock!
      problems = blockers
      raise NotAllowed, problems.join("\n") if problems.any?

      programs_to_suspend.each do |program|
        suspended_titles << program.title if program.suspend_for_withdrawal!(admin: kind == "admin" ? admin : nil)
      end
      user.update_columns(withdrawn_at: Time.current, withdrawal_kind: kind,
                          withdrawal_reason: kind == "admin" ? text : nil,
                          withdrawn_by_id: kind == "admin" ? admin.id : nil, updated_at: Time.current)
      user.sessions.delete_all
    end
    suspended_titles
  end
end
