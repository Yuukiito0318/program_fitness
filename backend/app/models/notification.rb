# 通知（出来事の通知, N1）: one event for one user. Created only through Notifier (one place).
#
# The title / body are built from kind + params when shown (KINDS below), so the wording is defined once and never
# copied into the database. params hold only what the text needs (program title, order number, dates, inquiry
# subject): never another user's personal data, operator notes, the hidden part of a suspension reason, the outcome of
# a report or who reported (N2). link_path is the screen the notification opens.
#
# read_at: opened by the user (N3). deleted_at: removed by the user (N4); not shown any more. Never deleted
# automatically (N9), except together with a withdrawn user's personal data (WithdrawnUserPurge).
class Notification < ApplicationRecord
  PER_PAGE = 20

  CATEGORIES = { "purchase" => "購入・販売", "refund" => "返金", "inquiry" => "お問い合わせ", "operator" => "運営の対応" }.freeze

  # kind => category and wording. %{...} are filled from params (dates are formatted when shown).
  KINDS = {
    "purchase_completed" => {
      category: "purchase", title: "購入が完了しました（デモ注文）",
      body: "「%{title}」を購入しました。注文番号：%{order_number}（デモのため実際の決済は行われていません）"
    },
    "program_purchased" => {
      category: "purchase", title: "プログラムが購入されました",
      body: "「%{title}」が購入されました（デモ注文）。"
    },
    "payout_recorded" => {
      category: "purchase", title: "支払いが完了しました（デモ）",
      body: "%{period}の販売分 %{amount}円の支払いが記録されました（デモのため、実際の支払いは行われません）。"
    },
    "refund_requested" => {
      category: "refund", title: "返金申請を受け付けました",
      body: "「%{title}」の返金申請を受け付けました。審査が終わるまで、このプログラムは閲覧できません。"
    },
    "refund_exception_registered" => {
      category: "refund", title: "返金申請を受け付けました",
      body: "「%{title}」について、運営が72時間経過後の返金申請（例外）を登録しました。審査が終わるまで、このプログラムは閲覧できません。"
    },
    "refund_received" => {
      category: "refund", title: "返金申請が届きました",
      body: "「%{title}」に返金申請が届きました。対応期限：%{deadline_at}（期限までに運営へ意見・対応申請を送れます）"
    },
    "refund_approved" => {
      category: "refund", title: "返金申請の審査結果：返金完了（デモ）",
      body: "「%{title}」の返金が完了しました（デモのため実際の返金は行われていません）。"
    },
    "refund_rejected" => {
      category: "refund", title: "返金申請の審査結果：却下",
      body: "「%{title}」の返金申請は却下されました。このプログラムを再び閲覧できます。"
    },
    "sales_refund_approved" => {
      category: "refund", title: "返金申請の審査結果：返金完了（デモ）",
      body: "「%{title}」への返金申請は、返金完了（デモ）となりました。"
    },
    "sales_refund_rejected" => {
      category: "refund", title: "返金申請の審査結果：却下",
      body: "「%{title}」への返金申請は却下されました。"
    },
    "inquiry_replied" => {
      category: "inquiry", title: "運営から返信がありました",
      body: "お問い合わせ「%{subject}」（No.%{inquiry_id}）に返信がありました。"
    },
    "inquiry_expected_reply_date" => {
      category: "inquiry", title: "回答予定日が設定されました",
      body: "お問い合わせ「%{subject}」（No.%{inquiry_id}）の回答予定日：%{date}"
    },
    # 4-4: 非公開・販売停止（以前の運営停止）・公開終了
    "program_admin_hidden" => {
      category: "operator", title: "プログラムが運営により非公開になりました",
      body: "「%{title}」を運営が非公開にしました。購入済みの方は引き続き閲覧できます。理由はマイプログラムのプレビューで確認できます。"
    },
    "program_admin_suspended" => {
      category: "operator", title: "プログラムが運営により販売停止になりました",
      body: "「%{title}」を運営が販売停止にしました（購入済みの方も閲覧できません）。理由はマイプログラムのプレビューで確認できます。"
    },
    "program_admin_ended" => {
      category: "operator", title: "プログラムが運営により公開終了になりました",
      body: "「%{title}」を運営が公開終了にしました（再び販売することはできません）。理由はマイプログラムのプレビューで確認できます。"
    },
    "program_admin_unsuspended" => {
      category: "operator", title: "運営による非公開・販売停止が解除されました",
      body: "「%{title}」の運営による非公開・販売停止が解除され、販売停止中に戻りました。販売を再開するかどうかはプレビューから選べます。"
    },
    "review_removed" => {
      category: "operator", title: "レビューが運営により削除されました",
      body: "「%{program_title}」へのレビューが、運営により削除されました。"
    },
    "report_closed" => {
      category: "operator", title: "通報の対応が終わりました",
      body: "%{target}への通報について、運営の対応が終わりました。"
    }
  }.freeze

  DATE_PARAMS = %w[deadline_at].freeze # ISO times shown as "2026年12月9日 10:00"
  DAY_PARAMS = %w[date].freeze         # ISO dates shown as "2026年12月10日"

  belongs_to :user

  scope :shown, -> { where(deleted_at: nil) }
  scope :unread, -> { where(read_at: nil) }

  validates :kind, inclusion: { in: KINDS.keys }

  def definition = KINDS.fetch(kind)
  def category = definition[:category]
  def category_label = CATEGORIES[category]
  def title = definition[:title]

  def body
    values = (params || {}).to_h { |key, value| [ key.to_sym, display_value(key, value) ] }
    format(definition[:body], **Hash.new("").merge(values))
  rescue KeyError, ArgumentError
    definition[:body].gsub(/%\{\w+\}/, "")
  end

  private
    def display_value(key, value)
      return I18n.l(Time.zone.parse(value.to_s), format: :long) if DATE_PARAMS.include?(key.to_s) && value.present?
      return I18n.l(Date.iso8601(value.to_s), format: :long) if DAY_PARAMS.include?(key.to_s) && value.present?

      value.to_s
    end
end
