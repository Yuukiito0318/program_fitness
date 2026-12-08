# 運営者・権限の管理（A1-A7）. Only operators with operator_management_access (checked on the server).
#
# GET   /api/admin/admin_users                      一覧（名前・メール・権限・状態・最終ログイン）+ 権限の説明
# GET   /api/admin/admin_users/:id                  詳細（無効化・有効化の履歴、A5/A6 でできない操作とその理由）
# POST  /api/admin/admin_users                      招待 { name, email_address, permissions: { column: bool } }
# PATCH /api/admin/admin_users/:id                  名前・権限の変更 { name?, permissions? }
# POST  /api/admin/admin_users/:id/resend_invitation  招待の再送（前のリンクは無効）
# POST  /api/admin/admin_users/:id/send_password_reset  パスワード再設定のメール（P2。無効・招待中・自分には送れない）
# POST  /api/admin/admin_users/:id/disable          無効化 { reason }（すぐにログイン・操作できなくなる）
# POST  /api/admin/admin_users/:id/enable           有効化
#
# Operators are never deleted (A4). An operator cannot remove their own operator management permission or disable
# themselves (A5), and the last active operator manager cannot lose it or be disabled (A6). The email address cannot
# be changed here (not decided). Passwords are never entered or shown here; invitation tokens are never returned or
# logged (A2, A7).
module Api
  module Admin
    class AdminUsersController < BaseController
      include SafeMailDelivery

      before_action :require_operator_management_access!
      before_action :set_admin_user, except: %i[index create]

      def index
        scope = AdminUser.order(:id)
        scope = filter_by_status(scope, params[:status])
        render json: { admin_users: scope.map { |a| row_json(a) }, permission_definitions: permission_definitions }
      end

      def show
        render json: { admin_user: detail_json(@admin_user), permission_definitions: permission_definitions }
      end

      def create
        admin = AdminUser.invite!(name: params[:name].to_s, email_address: params[:email_address].to_s,
                                  permissions: permission_params, invited_by: current_admin)
        audit!("invite_admin", admin, { name: admin.name, permissions: granted(admin.permissions) })
        mailed = deliver_mail_safely("operator invitation ##{admin.id}") { AdminMailer.invitation(admin) }
        render json: { message: mailed ? "招待しました。本人にパスワード設定のメールを送信します。" : "招待しました（メールを送信できませんでした。再送してください）。",
                       admin_user: detail_json(admin) }, status: :created
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end

      def update
        new_permissions = permission_params
        removing = new_permissions.key?("operator_management_access") && !new_permissions["operator_management_access"] &&
                   @admin_user.operator_management_access?
        blockers = @admin_user.management_blockers(actor: current_admin, remove_management: removing)
        return render json: { error: blockers.join("\n"), code: "not_allowed" }, status: :conflict if blockers.any?

        before_permissions = @admin_user.permissions
        before_name = @admin_user.name
        @admin_user.assign_attributes(new_permissions)
        @admin_user.name = params[:name].to_s if params.key?(:name)
        AdminUser.transaction do
          @admin_user.save!
          if before_permissions != @admin_user.permissions
            audit!("update_admin_permissions", @admin_user, { before: granted(before_permissions), after: granted(@admin_user.permissions) })
          end
          audit!("rename_admin", @admin_user, { before: before_name, after: @admin_user.name }) if before_name != @admin_user.name
        end
        render json: { message: "保存しました。", admin_user: detail_json(@admin_user) }
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.to_hash(true) }, status: :unprocessable_content
      end

      def resend_invitation
        unless @admin_user.invited? && @admin_user.enabled?
          return render json: { error: "招待中（パスワード未設定）で有効な運営者だけ、招待を再送できます。" }, status: :conflict
        end

        @admin_user.renew_invitation!
        audit!("resend_admin_invitation", @admin_user)
        mailed = deliver_mail_safely("operator invitation (resend) ##{@admin_user.id}") { AdminMailer.invitation(@admin_user) }
        render json: { message: mailed ? "招待を再送しました。前のリンクは使えなくなりました。" : "メールを送信できませんでした。" }
      end

      # POST /api/admin/admin_users/:id/send_password_reset  パスワード再設定のメール（P2・P3）
      # Not for disabled / invited operators or oneself (checked here). A re-send invalidates the previous link.
      def send_password_reset
        blockers = @admin_user.password_reset_blockers(actor: current_admin)
        return render json: { error: blockers.join("\n"), code: "not_allowed" }, status: :conflict if blockers.any?

        @admin_user.start_password_reset!
        audit!("send_admin_password_reset", @admin_user)
        mailed = deliver_mail_safely("operator password reset ##{@admin_user.id}") { AdminMailer.password_reset(@admin_user) }
        render json: { message: mailed ? "パスワード再設定のメールを送信しました。前に送ったリンクは使えなくなりました。" : "メールを送信できませんでした。" }
      end

      def disable
        return render json: { error: "この運営者はすでに無効です。" }, status: :conflict unless @admin_user.enabled?

        reason = params[:reason].to_s.strip
        return render json: { errors: { "reason" => [ "無効にする理由を入力してください" ] } }, status: :unprocessable_content if reason.empty?
        if reason.length > AdminUser::DISABLED_REASON_MAX_LENGTH
          return render json: { errors: { "reason" => [ "無効にする理由は#{AdminUser::DISABLED_REASON_MAX_LENGTH}文字以内で入力してください" ] } },
                        status: :unprocessable_content
        end
        blockers = @admin_user.management_blockers(actor: current_admin, disable: true)
        return render json: { error: blockers.join("\n"), code: "not_allowed" }, status: :conflict if blockers.any?

        AdminUser.transaction do
          @admin_user.update!(disabled_at: Time.current, disabled_reason: reason)
          @admin_user.admin_sessions.delete_all # logged out everywhere at once (A4)
          audit!("disable_admin", @admin_user, { reason: reason })
        end
        render json: { message: "無効にしました。この運営者はすぐにログイン・操作できなくなりました。", admin_user: detail_json(@admin_user) }
      end

      def enable
        return render json: { error: "この運営者はすでに有効です。" }, status: :conflict if @admin_user.enabled?

        AdminUser.transaction do
          @admin_user.update!(disabled_at: nil, disabled_reason: nil)
          audit!("enable_admin", @admin_user)
        end
        render json: { message: "有効にしました。", admin_user: detail_json(@admin_user) }
      end

      private
        def set_admin_user
          @admin_user = AdminUser.find_by(id: params[:id])
          render json: { error: "運営者が見つかりません。" }, status: :not_found unless @admin_user
        end

        def filter_by_status(scope, status)
          case status
          when "active" then scope.enabled.activated
          when "invited" then scope.enabled.where(password_set_at: nil)
          when "disabled" then scope.where.not(disabled_at: nil)
          else scope
          end
        end

        # Only known permission columns, as booleans.
        def permission_params
          raw = params[:permissions]
          raw = raw.to_unsafe_h if raw.respond_to?(:to_unsafe_h)
          return {} unless raw.is_a?(Hash)

          raw.to_h.slice(*AdminUser::PERMISSIONS.keys).transform_values { |v| ActiveModel::Type::Boolean.new.cast(v) == true }
        end

        def granted(permissions)
          permissions.select { |_, v| v }.keys
        end

        def permission_definitions
          AdminUser::PERMISSIONS.map { |column, d| { key: column, label: d[:label], description: d[:description] } }
        end

        def row_json(a)
          {
            id: a.id, name: a.name, email_address: a.email_address, status: a.status, permissions: a.permissions,
            last_login_at: a.last_login_at&.iso8601, created_at: a.created_at.iso8601, myself: a.id == current_admin.id
          }
        end

        def detail_json(a)
          history = AdminAuditLog.where(target: a, action: %w[invite_admin resend_admin_invitation disable_admin enable_admin set_admin_password
                                                             send_admin_password_reset reset_admin_password change_admin_password])
                                 .includes(:admin_user).order(created_at: :desc, id: :desc).limit(50)
          row_json(a).merge(
            invited_by: a.invited_by&.name,
            invitation_sent_at: a.invitation_sent_at&.iso8601,
            invitation_expires_at: a.invited? && a.invitation_sent_at ? (a.invitation_sent_at + AdminUser::INVITATION_EXPIRES_IN).iso8601 : nil,
            password_set_at: a.password_set_at&.iso8601,
            disabled_at: a.disabled_at&.iso8601,
            disabled_reason: a.disabled_reason,
            history: history.map do |log|
              { id: log.id, action: log.action, action_label: log.action_label, at: log.created_at.iso8601,
                by: log.admin_user.name, reason: log.metadata["reason"] }
            end,
            # A5 / A6: what cannot be done to this operator now, and why (the server checks again on every request)
            cannot_remove_management: a.management_blockers(actor: current_admin, remove_management: a.operator_management_access?).presence,
            cannot_disable: a.enabled? ? a.management_blockers(actor: current_admin, disable: true).presence : nil,
            # P3: why a password-reset email cannot be sent now (null = it can)
            cannot_send_password_reset: a.password_reset_blockers(actor: current_admin).presence,
            password_reset_sent_at: a.password_reset_sent_at&.iso8601
          )
        end
    end
  end
end
