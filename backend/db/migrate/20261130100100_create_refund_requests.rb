# 返金申請（デモ）. State only: no refund API is called and no money moves.
#
# status:
#   seller_reviewing   販売者確認中（申請受付。販売者は seller_deadline_at まで意見・対応申請を送れる）
#   operator_reviewing 運営審査中（販売者が対応申請済み）。販売者の期限切れも運営審査中として扱う（運営が直接審査）
#   rejected           返金却下（購入者の閲覧権限を回復）
#   refunded           返金完了（デモ。運営の承認で即時にこの状態。実際の返金処理はしない）
#
# One request per demo purchase. Every step is also kept in refund_events (append-only).
# No card / bank account information is stored.
class CreateRefundRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :refund_requests do |t|
      t.references :demo_program_access, null: false, foreign_key: true, index: { unique: true }
      t.references :buyer, null: false, foreign_key: { to_table: :users }
      t.references :seller, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :status, null: false
      t.text :reason, null: false
      t.datetime :requested_at, null: false
      t.datetime :seller_deadline_at, null: false

      # 72時間経過後に運営が例外として受け付けた申請
      t.boolean :exception, null: false, default: false
      t.text :exception_reason
      t.references :exception_by, foreign_key: { to_table: :admin_users }

      t.text :seller_opinion
      t.datetime :seller_responded_at

      t.string :decision
      t.text :decision_reason
      t.references :decided_by, foreign_key: { to_table: :admin_users }
      t.datetime :decided_at
      t.datetime :refunded_at

      t.timestamps
    end
    add_index :refund_requests, %i[status requested_at]
    add_index :refund_requests, :requested_at

    create_table :refund_events do |t|
      t.references :refund_request, null: false, foreign_key: true
      t.string :actor_type, null: false # buyer / seller / admin / system
      t.bigint :actor_id
      t.string :action, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :refund_events, %i[refund_request_id created_at]
  end
end
