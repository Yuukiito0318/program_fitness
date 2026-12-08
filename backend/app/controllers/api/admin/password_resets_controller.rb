# New password from the reset link an operator manager sent (P2). No login needed.
#
# POST /api/admin/password_reset/verify  { token }                                  リンクの確認（名前・期限を返す）
# POST /api/admin/password_reset         { token, password, password_confirmation } 新しいパスワードの設定
#
# The token goes in the request body (never in the URL / access logs; "token" is filtered from parameter logs).
# A link is invalid when expired (AdminUser::INVITATION_EXPIRES_IN), re-sent, already used (the password changed), or
# when the operator is disabled or still invited. Setting the password logs out every session (P5) and is recorded
# in the audit log as the operator themself (never the password or the token).
module Api
  module Admin
    class PasswordResetsController < BaseController
      allow_unauthenticated_admin_access
      rate_limit to: 10, within: 15.minutes, with: -> { render_rate_limited }

      INVALID_LINK = "このリンクは無効か、有効期限が切れています。運営の管理者に再送を依頼してください。".freeze

      def verify
        admin = resettable_admin
        return render json: { error: INVALID_LINK, code: "invalid_link" }, status: :unprocessable_content unless admin

        render json: { admin_user: { name: admin.name, email_address: admin.email_address,
                                     expires_at: (admin.password_reset_sent_at + AdminUser::INVITATION_EXPIRES_IN).iso8601 },
                       password_min_length: AdminUser::PASSWORD_MIN_LENGTH }
      end

      def create
        admin = resettable_admin
        return render json: { error: INVALID_LINK, code: "invalid_link" }, status: :unprocessable_content unless admin

        if admin.reset_password!(password: params[:password].to_s, password_confirmation: params[:password_confirmation].to_s)
          AdminAuditLog.record!(admin: admin, action: "reset_admin_password", target: admin, ip_address: request.remote_ip)
          render json: { message: "新しいパスワードを設定しました。運営画面にログインしてください。" }
        else
          render json: { errors: admin.errors.to_hash(true) }, status: :unprocessable_content
        end
      end

      private
        def resettable_admin
          admin = AdminUser.find_by_token_for(:password_reset, params[:token].to_s)
          admin if admin&.enabled? && admin.password_set? && admin.password_reset_sent_at
        end
    end
  end
end
