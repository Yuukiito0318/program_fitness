# Operator permissions for refund requests (separate viewing and final decision).
#   refund_view_access     : 返金申請の一覧・詳細を閲覧できる
#   refund_decision_access : 返金申請の最終判断（承認・却下）と、72時間経過後の例外申請の登録ができる（閲覧も可）
class AddRefundPermissionsToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :refund_view_access, :boolean, null: false, default: false
    add_column :admin_users, :refund_decision_access, :boolean, null: false, default: false
  end
end
