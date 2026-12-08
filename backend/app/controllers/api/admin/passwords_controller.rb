# PATCH /api/admin/password  運営者が自分のパスワードを変更（P1） { current_password, password, password_confirmation }
#
# The current password is checked (has_secure_password's password_challenge). Same rule as every operator password
# (AdminUser::PASSWORD_MIN_LENGTH). Afterwards every other session of this operator is logged out; this screen's
# session stays (P5, assumption). Recorded in the audit log without the password.
module Api
  module Admin
    class PasswordsController < BaseController
      rate_limit to: 10, within: 15.minutes, only: :update, with: -> { render_rate_limited }

      def update
        admin = current_admin
        if params[:password].blank?
          admin.errors.add(:password, :blank)
          return render_password_errors(admin)
        end

        # to_s: a missing value must fail the check instead of skipping it.
        if admin.update(password_challenge: params[:current_password].to_s, password: params[:password],
                        password_confirmation: params[:password_confirmation].to_s)
          admin.admin_sessions.where.not(id: Current.admin_session.id).delete_all
          audit!("change_admin_password", admin)
          render json: { message: "パスワードを変更しました。ほかの端末のログインは解除されました。" }
        else
          render_password_errors(admin)
        end
      ensure
        admin&.password_challenge = nil
      end

      private
        # The screen's field is named current_password.
        def render_password_errors(admin)
          errors = admin.errors.to_hash(true)
          errors["current_password"] = errors.delete(:password_challenge) if errors.key?(:password_challenge)
          render json: { errors: errors }, status: :unprocessable_content
        end
    end
  end
end
