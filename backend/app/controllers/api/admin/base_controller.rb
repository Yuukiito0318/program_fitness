# Base class for every admin API (/api/admin/*).
# The user login check is replaced by the operator login check, which runs before every action
# (permissions are enforced here on the server, not only by hiding screens).
module Api
  module Admin
    class BaseController < ApplicationController
      allow_unauthenticated_access # no user login needed...
      include AdminAuthentication  # ...but an operator login is required (before_action :require_admin)
      include AdminCsvExport       # 4-1 CSV出力 (export actions of the list controllers)

      private
        # How a user is shown on every operator screen (lists and details). F5:
        #   - personal data erased (W8): 「退会したユーザー（個人情報削除済み）」
        #   - withdrawn, within the retention period: the nickname followed by 「（退会済み）」
        # withdrawn / personal_data_erased are returned too. The email address only with personal_info_access
        # (never the placeholder address of an erased user).
        def admin_user_ref(user, with_suspended: false)
          json = { id: user.id, nickname: admin_display_name(user), withdrawn: user.withdrawn?,
                   personal_data_erased: user.personal_data_erased? }
          json[:suspended] = user.suspended? if with_suspended
          if current_admin.personal_info_access?
            json[:email_address] = user.personal_data_erased? ? nil : user.email_address
          end
          json
        end

        def admin_display_name(user)
          return User::ERASED_DISPLAY_NAME if user.personal_data_erased?
          return "#{user.nickname || '（ニックネーム未設定）'}（退会済み）" if user.withdrawn?

          user.nickname
        end

        # Same rule as user management: nickname (partial); email (partial) only with personal_info_access;
        # user ID ("12" or "#12"), the same as the refund review list.
        def matching_user_ids(raw)
          q = raw.to_s.strip.first(100)
          conditions = [ "users.nickname ILIKE :p" ]
          conditions << "users.email_address ILIKE :p" if current_admin.personal_info_access?
          id = q[/\A#?(\d+)\z/, 1]&.to_i
          conditions << "users.id = :id" if id
          User.where(conditions.join(" OR "), p: "%#{User.sanitize_sql_like(q)}%", id: id).select(:id)
        end

        def require_personal_info_access!
          return if current_admin.personal_info_access?

          render json: { error: "個人情報を閲覧する権限がありません。" }, status: :forbidden
        end

        # Reply / change status / assign / add notes to inquiries.
        def require_inquiry_management_access!
          return if current_admin.inquiry_management_access?

          render json: { error: "お問い合わせを管理する権限がありません。" }, status: :forbidden
        end

        # Create / edit / publish / unpublish news.
        def require_news_management_access!
          return if current_admin.news_management_access?

          render json: { error: "ニュースを管理する権限がありません。" }, status: :forbidden
        end

        # View refund requests (list / detail). The decision permission includes viewing.
        def require_refund_view_access!
          return if current_admin.can_view_refunds?

          render json: { error: "返金申請を閲覧する権限がありません。" }, status: :forbidden
        end

        # Final decision on refund requests and registering 72h-exception requests.
        def require_refund_decision_access!
          return if current_admin.refund_decision_access?

          render json: { error: "返金申請を判断する権限がありません。" }, status: :forbidden
        end

        # Record payments to sellers (demo).
        def require_payout_management_access!
          return if current_admin.payout_management_access?

          render json: { error: "支払いを記録する権限がありません。" }, status: :forbidden
        end

        # Operators and the audit log (A1): invite, change permissions, disable / enable, read the audit log.
        def require_operator_management_access!
          return if current_admin.operator_management_access?

          render json: { error: "運営者を管理する権限がありません。" }, status: :forbidden
        end

        # Normal operations on user accounts (suspend / unsuspend).
        def require_user_management_access!
          return if current_admin.user_management_access?

          render json: { error: "ユーザーの停止・解除を行う権限がありません。" }, status: :forbidden
        end
    end
  end
end
