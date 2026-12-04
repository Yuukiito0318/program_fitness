# The logged-in user's demo purchases (購入履歴) and the purchased-program view.
#
# GET /api/my/purchases      購入履歴（購入日、金額、支払い方法、状況、返金申請の状況）
# GET /api/my/purchases/:id  購入したプログラムの閲覧。閲覧権限がない場合（返金審査中・返金完了など）は
#                            プログラムの内容をレスポンスに含めない（画面で隠すだけにしない）
#
# Purchases are development-only demo accesses (see DemoProgramAccess). Always empty outside development/test.
module Api
  module My
    class PurchasesController < ApplicationController
      include PurchaseRefundJson

      def index
        accesses = current_user.demo_program_accesses.listable.includes(:refund_request, :program, :seller).order(purchased_at: :desc, id: :desc)
        now = Time.current
        render json: { purchases: accesses.map { |a| purchase_json(a, now) } }
      end

      def show
        access = current_user.demo_program_accesses.listable.includes(:refund_request, :program, :seller).find_by(id: params[:id])
        return render json: { error: "購入履歴が見つかりません。" }, status: :not_found unless access

        json = purchase_json(access)
        if access.viewable?
          json[:content] = { days: access.days }
          # Spec: 閲覧画面に購入者のニックネームと注文番号の一部を透かし表示する（メールアドレスなどは表示しない）。
          json[:watermark] = { nickname: current_user.nickname, order_suffix: access.order_number.last(4) }
        end
        render json: { purchase: json }
      end
    end
  end
end
