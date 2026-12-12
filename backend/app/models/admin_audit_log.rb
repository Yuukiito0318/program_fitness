# Operator action log (spec: 管理者が誰の、どのデータに、いつ、何を行ったか記録する).
# Append-only: records are never updated or deleted by the application.
class AdminAuditLog < ApplicationRecord
  ACTIONS = {
    "admin_login" => "運営者ログイン",
    "view_user" => "ユーザー詳細の閲覧",
    "suspend_user" => "アカウント停止",
    "unsuspend_user" => "アカウント停止解除",
    "withdraw_user" => "退会処理（運営）",
    "invite_admin" => "運営者の招待",
    "resend_admin_invitation" => "運営者の招待の再送",
    "update_admin_permissions" => "運営者の権限の変更",
    "rename_admin" => "運営者の名前の変更",
    "disable_admin" => "運営者の無効化",
    "enable_admin" => "運営者の有効化",
    "set_admin_password" => "運営者のパスワード設定（招待から）",
    "change_admin_password" => "運営者のパスワード変更（本人）",
    "send_admin_password_reset" => "運営者へのパスワード再設定メールの送信",
    "reset_admin_password" => "運営者のパスワード再設定（再設定のリンクから）",
    "view_audit_log" => "運営操作履歴の詳細の閲覧",
    "retract_announcement" => "お知らせの配信取り消し",
    "create_announcement" => "お知らせの作成",
    "update_announcement" => "お知らせの編集",
    "publish_announcement" => "お知らせの配信",
    "create_news" => "ニュース作成",
    "update_news" => "ニュース編集",
    "publish_news" => "ニュース公開",
    "unpublish_news" => "ニュース非公開",
    "view_inquiry" => "問い合わせの閲覧",
    "reply_inquiry" => "問い合わせへの返信",
    "update_inquiry" => "問い合わせの対応状況・担当者の変更",
    "add_inquiry_note" => "問い合わせ内部メモの追加",
    "view_refund_request" => "返金申請の閲覧",
    "view_order" => "購入・販売履歴（デモ注文）の閲覧",
    "view_review" => "レビューの閲覧",
    "view_program" => "商品（プログラム）の閲覧",
    "view_report" => "通報の閲覧",
    "update_report" => "通報の対応状況の変更",
    "admin_hide_program" => "商品の非公開（運営）",
    "admin_suspend_program" => "商品の販売停止（運営。以前の運営停止）",
    "admin_end_program" => "商品の公開終了（運営）",
    "admin_unsuspend_program" => "商品の非公開・販売停止の解除",
    "remove_review" => "レビューの削除（運営）",
    "export_csv" => "CSV出力",
    "record_payout" => "販売者への支払いの記録（デモ）",
    "decide_refund_request" => "返金申請の判断（承認・却下）",
    "register_refund_exception" => "72時間経過後の返金例外申請の登録",
    "refund_decision_rejected" => "返金申請の判断の拒否（権限なし・処理済みなど）"
  }.freeze

  belongs_to :admin_user
  belongs_to :target, polymorphic: true, optional: true

  validates :action, inclusion: { in: ACTIONS.keys }

  before_update { raise ActiveRecord::ReadOnlyRecord, "audit logs are append-only" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "audit logs are append-only" }

  def self.record!(admin:, action:, target: nil, metadata: {}, ip_address: nil)
    create!(admin_user: admin, action: action, target: target, metadata: metadata, ip_address: ip_address)
  end

  def action_label
    ACTIONS[action]
  end
end
