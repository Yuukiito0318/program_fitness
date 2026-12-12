# POST /api/my/demo_orders  { demo_order: { program_id, payment_method } }
#
# Creates a demo order (DemoProgramAccess) when the checkout DEMO is completed. Development / test only:
# 404 in any other environment (and DemoProgramAccess refuses to be created there as well).
#
# - Only program_id and payment_method ("card" / "konbini", a display label) are accepted. Card numbers,
#   expiry, security code, card holder, bank details, etc. are never sent by the demo screen and are not
#   permitted here. No payment is made and no external service is called.
# - Price comes from the program; the purchase completion time is the server's current time.
# - Checks (all on the server): email address verified (decided for the demo), purchase requirements
#   (筋トレ: 18+ and 3+ years, the addendum's rule; ダイエット・健康: 18+ only, decision D6 — Program#purchase_requirements_met?),
#   program publicly visible, not the user's own program (assumption), konbini only 1,000 JPY or more
#   (provisional rule), not already purchased (one active demo order per user and program).
module Api
  module My
    class DemoOrdersController < ApplicationController
      # Runs before the login check, so outside development / test the endpoint is always 404.
      prepend_before_action :require_demo_environment

      def create
        attrs = params.expect(demo_order: %i[program_id payment_method])

        unless current_user.email_verified?
          return render_refused(:forbidden, "email_not_verified",
                                "メールアドレスの確認が済んでいないため、注文は作成されていません（デモ）。マイページから確認メールを再送できます。")
        end
        program = Program.publicly_visible.includes(days: :exercises).find_by(id: attrs[:program_id])
        return render json: { error: "プログラムが見つかりません。", code: "program_not_found" }, status: :not_found unless program

        # D6: 筋トレ = 18歳以上・トレーニング歴3年以上 / ダイエット・健康 = 18歳以上（歴は問わない）
        unless program.purchase_requirements_met?(current_user)
          return render_refused(:forbidden, "purchase_requirements_not_met",
                                "購入条件（#{Program.purchase_requirements_label(program.genre)}）を満たしていないため、注文は作成されていません（デモ）。")
        end

        # Assumption (not in the spec / addendum 7章 #12 要確認): a user cannot buy their own program.
        if program.user_id == current_user.id
          return render_refused(:forbidden, "own_program", "自分が作成したプログラムは購入できないため、注文は作成されていません（デモ）。")
        end

        method = attrs[:payment_method].to_s
        unless DemoProgramAccess::PAYMENT_METHODS.key?(method)
          return render json: { errors: { "payment_method" => [ "支払い方法を選んでください" ] } }, status: :unprocessable_content
        end
        if method == "konbini" && program.price.to_i < DemoProgramAccess::KONBINI_MIN_PRICE
          return render_refused(:unprocessable_content, "konbini_unavailable",
                                "このデモでは、コンビニ決済は1,000円以上のプログラムで利用できます。実際の条件はStripe Connectの審査・契約後に確定します。")
        end

        existing = current_user.demo_program_accesses.active.find_by(program_id: program.id)
        return render_already_purchased(existing) if existing

        # Lock the program row (the same lock as the seller's "return to draft" / suspend), then re-check that
        # it is still on sale, so a purchase and a status change cannot interleave.
        access = program.with_lock do
          program.published? && program.published_at ? DemoProgramAccess.grant!(user: current_user, program: program, payment_method: method) : nil
        end
        return render json: { error: "プログラムが見つかりません。", code: "program_not_found" }, status: :not_found unless access

        Notifier.purchase_completed(access) # 通知（N1）: buyer and seller. A failure never undoes the order.
        render json: { message: "デモ注文として購入履歴に保存しました（実際の決済はありません）。", order: order_json(access) },
               status: :created
      rescue ActiveRecord::RecordNotUnique
        render_already_purchased(current_user.demo_program_accesses.active.find_by(program_id: attrs[:program_id]))
      end

      private
        def require_demo_environment
          return if DemoProgramAccess.enabled_environment?

          render json: { error: "見つかりません。" }, status: :not_found
        end

        def render_refused(status, code, message)
          render json: { error: message, code: code }, status: status
        end

        def render_already_purchased(existing)
          render json: { error: "このプログラムは購入済みです（デモ注文）。購入履歴から確認できます。", code: "already_purchased",
                         purchase_id: existing&.id }, status: :conflict
        end

        def order_json(access)
          {
            purchase_id: access.id,
            order_number: access.order_number,
            purchased_at: access.purchased_at.iso8601,
            price: access.price,
            payment_method: access.payment_method,
            payment_method_label: access.payment_method_label
          }
        end
    end
  end
end
