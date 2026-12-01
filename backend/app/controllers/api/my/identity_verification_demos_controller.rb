# 本人確認（デモ, decision S1）. Development / test only — 404 elsewhere (checked before the login check).
#
# POST   /api/my/identity_verification_demo  本人確認を完了したことにする（日時だけを記録）
# DELETE /api/my/identity_verification_demo  取り消す（動作確認のやり直し用）
#
# No real identity verification is performed and no documents, images, ID numbers or other data are accepted.
module Api
  module My
    class IdentityVerificationDemosController < ApplicationController
      include UserJson

      prepend_before_action :require_demo_environment

      def create
        current_user.update!(identity_verified_demo_at: Time.current) unless current_user.identity_verified_demo_at
        render json: { message: "本人確認を完了したことにしました（デモ）。実際の本人確認は行われていません。", user: user_json(current_user) }
      end

      def destroy
        current_user.update!(identity_verified_demo_at: nil)
        render json: { message: "本人確認（デモ）を取り消しました。", user: user_json(current_user) }
      end

      private
        def require_demo_environment
          return if User.identity_verification_demo_enabled?

          render json: { error: "見つかりません。" }, status: :not_found
        end
    end
  end
end
