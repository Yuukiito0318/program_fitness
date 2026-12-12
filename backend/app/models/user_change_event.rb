# 4-3 ユーザー情報の変更履歴: WHICH items of a user's own information were changed and WHEN — never the values before
# or after (decided). Shown to operators on the user detail screen. Deleted with the rest of the personal data one year
# after withdrawal (WithdrawnUserPurge). Append-only.
#
# Recorded by User (after an update of a tracked column) and by the profile image API (registered / removed).
# Changes made by the system itself (email verification, withdrawal, the erasure) are not recorded: they use other
# columns or update_columns.
class UserChangeEvent < ApplicationRecord
  FIELD_LABELS = {
    "nickname" => "ニックネーム",
    "email_address" => "メールアドレス",
    "bio" => "自己紹介",
    "birth_date" => "生年月日",
    "training_started_on" => "トレーニング開始年月",
    "avatar" => "プロフィール画像"
  }.freeze
  # Columns of users whose changes are recorded (the profile image is recorded by the API)
  TRACKED_COLUMNS = (FIELD_LABELS.keys - [ "avatar" ]).freeze

  belongs_to :user

  validates :fields, presence: true
  validate { errors.add(:fields, :inclusion) unless (fields - FIELD_LABELS.keys).empty? }

  before_update { raise ActiveRecord::ReadOnlyRecord, "user change events are append-only" }

  def self.record!(user, fields)
    fields = fields.map(&:to_s) & FIELD_LABELS.keys
    create!(user: user, fields: fields) if fields.any?
  end

  def field_labels = fields.map { |f| FIELD_LABELS[f] }
end
