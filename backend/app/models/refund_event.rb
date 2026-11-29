# One step of a refund request (spec: 状態遷移を記録する). Append-only.
class RefundEvent < ApplicationRecord
  ACTIONS = {
    "requested" => "返金申請（購入者）",
    "exception_registered" => "72時間経過後の例外申請を登録（運営）",
    "viewing_suspended" => "プログラムの閲覧を停止",
    "seller_responded" => "販売者が運営へ意見・対応申請",
    "operator_direct_review" => "販売者の対応期限切れ・運営が直接審査",
    "approved" => "運営の判断：承認",
    "rejected" => "運営の判断：却下",
    "refund_completed_demo" => "返金完了（デモ・実際の返金処理はなし）",
    "viewing_restored" => "プログラムの閲覧を再開"
  }.freeze
  ACTOR_TYPES = %w[buyer seller admin system].freeze

  belongs_to :refund_request

  validates :action, inclusion: { in: ACTIONS.keys }
  validates :actor_type, inclusion: { in: ACTOR_TYPES }

  before_update { raise ActiveRecord::ReadOnlyRecord, "refund events are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "refund events are append-only" }

  def action_label
    ACTIONS[action]
  end
end
