# Password setting from the invitation link (A2). No login needed.
#
# POST /api/admin/password_setup/verify  { token }                           リンクの確認（名前・期限を返す）
# POST /api/admin/password_setup         { token, password, password_confirmation }  パスワードの設定
#
# The token is sent in the request body (not the URL) so it never appears in access logs ("token" is also filtered
# from the parameter logs). A link is invalid when it expired (AdminUser::INVITATION_EXPIRES_IN), when the
# invitation was re-sent, when the password was already set (one use), or when the operator is disabled.
# Setting the password is recorded in the audit log as the operator themself (never the password or the token).
module Api
  module Admin
    class PasswordSetupsController < BaseController
      allow_unauthenticated_admin_access
      rate_limit to: 10, within: 15.minutes, with: -> { render_rate_limited }

      INVALID_LINK = "このリンクは無効か、有効期限が切れています。招待した運営者に再送を依頼してください。".freeze

      def verify
        admin = invited_admin
        return render json: { error: INVALID_LINK, code: "invalid_link" }, status: :unprocessable_content unless admin

        render json: { admin_user: { name: admin.name, email_address: admin.email_address,
                                     expires_at: (admin.invitation_sent_at + AdminUser::INVITATION_EXPIRES_IN).iso8601 },
                       password_min_length: AdminUser::PASSWORD_MIN_LENGTH }
      end

      def create
        admin = invited_admin
        return render json: { error: INVALID_LINK, code: "invalid_link" }, status: :unprocessable_content unless admin

        if admin.accept_invitation!(password: params[:password].to_s, password_confirmation: params[:password_confirmation].to_s)
          AdminAuditLog.record!(admin: admin, action: "set_admin_password", target: admin, ip_address: request.remote_ip)
          render json: { message: "パスワードを設定しました。運営画面にログインしてください。" }
        else
          render json: { errors: admin.errors.to_hash(true) }, status: :unprocessable_content
        end
      end

      private
        def invited_admin
          admin = AdminUser.find_by_token_for(:invitation, params[:token].to_s)
          admin if admin&.enabled? && admin.invited?
        end
    end
  end
end
