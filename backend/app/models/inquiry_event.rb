# History of an inquiry (spec: 問い合わせ・返信・状態変更の履歴を記録). Append-only.
class InquiryEvent < ApplicationRecord
  ACTIONS = {
    "created" => "問い合わせ受付",
    "user_replied" => "利用者から追加返信",
    "replied" => "運営から返信",
    "status_changed" => "対応状況の変更",
    "assigned" => "担当者の変更",
    "expected_reply_set" => "回答予定日の設定",
    "note_added" => "内部メモの追加"
  }.freeze

  belongs_to :inquiry

  validates :actor_type, inclusion: { in: %w[user guest admin] }
  validates :actor_id, presence: true, unless: -> { actor_type == "guest" }
  validates :action, inclusion: { in: ACTIONS.keys }

  before_update { raise ActiveRecord::ReadOnlyRecord, "inquiry events are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "inquiry events are append-only" }
end
