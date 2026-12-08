require "test_helper"

# 運営者・権限の管理と運営操作履歴（2026-12-06 の決定 A1-A7）.
class AdminOperatorsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  NEW_PASSWORD = "new-operator-pass-1"
  START = Time.zone.local(2026, 12, 6, 10, 0, 0)

  setup do
    travel_to START
    @manager = AdminUser.create!(email_address: "manager@example.com", name: "管理者", password: PASSWORD,
                                 operator_management_access: true, inquiry_management_access: true)
    @staff = AdminUser.create!(email_address: "staff@example.com", name: "スタッフ", password: PASSWORD)
  end

  # ---- A1: permission ----
  test "A1: only operators with the operator management permission can manage operators and read the audit log" do
    [ [ :get, "/api/admin/admin_users" ], [ :get, "/api/admin/admin_users/#{@staff.id}" ], [ :get, "/api/admin/audit_logs" ],
      [ :post, "/api/admin/admin_users" ], [ :patch, "/api/admin/admin_users/#{@staff.id}" ],
      [ :post, "/api/admin/admin_users/#{@staff.id}/disable" ], [ :post, "/api/admin/admin_users/#{@staff.id}/enable" ] ].each do |verb, path|
      send(verb, path, headers: HEADERS, as: :json)
      assert_response :unauthorized, "#{verb} #{path} without login"
    end

    login(@staff)
    get "/api/admin/admin_users"
    assert_response :forbidden
    get "/api/admin/audit_logs"
    assert_response :forbidden
    post "/api/admin/admin_users", params: { name: "x", email_address: "x@example.com" }, headers: HEADERS, as: :json
    assert_response :forbidden

    login(@manager)
    get "/api/admin/admin_users"
    assert_response :ok
    body = response.parsed_body
    assert_equal %w[管理者 スタッフ], body["admin_users"].map { |a| a["name"] }
    assert_equal "operator_management_access", body["permission_definitions"].last["key"]
    assert_not_includes response.body, "password"
    get "/api/admin/audit_logs"
    assert_response :ok

    @manager.update!(disabled_at: Time.current)
    get "/api/admin/admin_users"
    assert_response :unauthorized, "a disabled operator's session is refused"
  end

  # ---- A2: invitation ----
  test "A2: an invitation emails a link; the invitee sets a password from it and can log in" do
    login(@manager)
    assert_enqueued_email_with AdminMailer, :invitation, args: ->(args) { args.first.email_address == "new@example.com" } do
      post "/api/admin/admin_users", params: { name: "新人", email_address: "new@example.com",
                                               permissions: { news_management_access: true, personal_info_access: false, bogus: true } },
                                     headers: HEADERS, as: :json
    end
    assert_response :created
    invitee = AdminUser.find_by!(email_address: "new@example.com")
    assert_equal [ "invited", true, false ], [ invitee.status, invitee.news_management_access, invitee.personal_info_access ]
    assert_equal @manager, invitee.invited_by

    mail = AdminMailer.invitation(invitee)
    text = mail.text_part.body.to_s
    token = text[%r{/admin/set-password\?token=(\S+)}, 1]
    assert token.present?
    assert_match "2026年12月7日 10:00 まで（24時間）", text
    assert_no_match(/ニュース管理|権限/, text, "no permission list in the email")

    # Before setting the password the invitee cannot log in (not even with a guessed password)
    post "/api/admin/session", params: { email_address: "new@example.com", password: NEW_PASSWORD }, headers: HEADERS, as: :json
    assert_response :unauthorized

    post "/api/admin/password_setup/verify", params: { token: CGI.unescape(token) }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "新人", response.parsed_body["admin_user"]["name"]
    post "/api/admin/password_setup", params: { token: CGI.unescape(token), password: "short", password_confirmation: "short" },
                                      headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("password")
    post "/api/admin/password_setup", params: { token: CGI.unescape(token), password: NEW_PASSWORD, password_confirmation: "different-pass-1" },
                                      headers: HEADERS, as: :json
    assert_response :unprocessable_content

    post "/api/admin/password_setup", params: { token: CGI.unescape(token), password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
                                      headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "active", invitee.reload.status
    post "/api/admin/session", params: { email_address: "new@example.com", password: NEW_PASSWORD }, headers: HEADERS, as: :json
    assert_response :created
    assert response.parsed_body["admin"]["news_management_access"]

    # The link is used up
    post "/api/admin/password_setup/verify", params: { token: CGI.unescape(token) }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
  end

  test "A2: expired links and links from before a re-send do not work" do
    login(@manager)
    post "/api/admin/admin_users", params: { name: "新人", email_address: "new@example.com" }, headers: HEADERS, as: :json
    invitee = AdminUser.find_by!(email_address: "new@example.com")
    old_token = invitee.generate_token_for(:invitation)

    travel 1.minute
    post "/api/admin/admin_users/#{invitee.id}/resend_invitation", headers: HEADERS, as: :json
    assert_response :ok
    post "/api/admin/password_setup/verify", params: { token: old_token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content, "the link from before the re-send is invalid"
    new_token = invitee.reload.generate_token_for(:invitation)
    post "/api/admin/password_setup/verify", params: { token: new_token }, headers: HEADERS, as: :json
    assert_response :ok

    travel 24.hours + 1.minute
    post "/api/admin/password_setup", params: { token: new_token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
                                      headers: HEADERS, as: :json
    assert_response :unprocessable_content, "expired"
    assert invitee.reload.invited?

    login(@manager)
    post "/api/admin/admin_users/#{@staff.id}/resend_invitation", headers: HEADERS, as: :json
    assert_response :conflict, "only invited operators get an invitation"
  end

  # ---- A3: audit log ----
  test "A3: the audit log is filtered by operator, action, period and target, and cannot be changed" do
    user = users(:one)
    AdminAuditLog.record!(admin: @staff, action: "view_user", target: user, metadata: { personal_info: false })
    travel 1.day
    AdminAuditLog.record!(admin: @manager, action: "suspend_user", target: user, metadata: { user_reason: "規約違反" })
    AdminAuditLog.record!(admin: @manager, action: "admin_login")
    login(@manager) # adds an admin_login entry now

    get "/api/admin/audit_logs", params: { admin_user_id: @staff.id }
    assert_equal [ "view_user" ], response.parsed_body["audit_logs"].map { |l| l["action"] }
    get "/api/admin/audit_logs", params: { action_type: "suspend_user" }
    log = response.parsed_body["audit_logs"].sole
    assert_equal [ "アカウント停止", "ユーザー", "/admin/users/#{user.id}" ], log.values_at("action_label", "target_type_label", "target_path")
    get "/api/admin/audit_logs", params: { from: "2026-12-06", to: "2026-12-06" }
    assert_equal [ "view_user" ], response.parsed_body["audit_logs"].map { |l| l["action"] }
    get "/api/admin/audit_logs", params: { target_type: "User", target_id: "##{user.id}" }
    assert_equal %w[suspend_user view_user], response.parsed_body["audit_logs"].map { |l| l["action"] }
    get "/api/admin/audit_logs/#{log['id']}"
    assert_equal({ "user_reason" => "規約違反" }, response.parsed_body["audit_log"]["metadata"])

    # No routes to change or delete the log
    patch "/api/admin/audit_logs/#{log['id']}", params: { action: "x" }, headers: HEADERS, as: :json
    assert_response :not_found
    delete "/api/admin/audit_logs/#{log['id']}", headers: HEADERS, as: :json
    assert_response :not_found
    assert_equal "suspend_user", AdminAuditLog.find(log["id"]).action
    routes = Rails.application.routes.routes.map { |r| [ r.verb, r.path.spec.to_s ] }.select { |_, path| path.include?("audit_logs") }
    assert_equal [ "GET" ], routes.map(&:first).uniq, "only GET routes exist for the audit log"
  end

  # ---- A4: disable / enable ----
  test "A4: disabling needs a reason, logs the operator out at once and refuses logins; enabling restores them" do
    login(@staff)
    staff_cookie = cookies[:admin_session_id]
    login(@manager)
    post "/api/admin/admin_users/#{@staff.id}/disable", params: { reason: " " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "無効にする理由を入力してください" ], response.parsed_body["errors"]["reason"]
    post "/api/admin/admin_users/#{@staff.id}/disable", params: { reason: "退職のため" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal [ "disabled", "退職のため", 0 ], [ @staff.reload.status, @staff.disabled_reason, @staff.admin_sessions.count ]

    cookies[:admin_session_id] = staff_cookie
    get "/api/admin/session"
    assert_response :unauthorized, "the open session no longer works"
    post "/api/admin/session", params: { email_address: @staff.email_address, password: PASSWORD }, headers: HEADERS, as: :json
    assert_response :unauthorized

    login(@manager)
    get "/api/admin/admin_users/#{@staff.id}"
    assert_equal [ "退職のため" ], response.parsed_body["admin_user"]["history"].map { |h| h["reason"] }.compact
    post "/api/admin/admin_users/#{@staff.id}/enable", headers: HEADERS, as: :json
    assert_response :ok
    login(@staff)
  end

  # ---- A5 / A6 ----
  test "A5: an operator cannot remove their own operator management permission or disable themselves" do
    other_manager = AdminUser.create!(email_address: "manager2@example.com", name: "管理者2", password: PASSWORD,
                                      operator_management_access: true)
    login(@manager)
    patch "/api/admin/admin_users/#{@manager.id}", params: { permissions: { operator_management_access: false } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "自分自身の運営者管理の権限は外せません。", response.parsed_body["error"]
    post "/api/admin/admin_users/#{@manager.id}/disable", params: { reason: "テスト" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "自分自身を無効にすることはできません。", response.parsed_body["error"]
    assert @manager.reload.operator_management_access? && @manager.enabled?

    # Other changes to oneself are fine; and another manager can be changed
    patch "/api/admin/admin_users/#{@manager.id}", params: { name: "管理者（改名）", permissions: { news_management_access: true } },
                                                   headers: HEADERS, as: :json
    assert_response :ok
    patch "/api/admin/admin_users/#{other_manager.id}", params: { permissions: { operator_management_access: false } }, headers: HEADERS, as: :json
    assert_response :ok
  end

  test "A6: the last active operator manager cannot lose the permission or be disabled" do
    second = AdminUser.create!(email_address: "manager2@example.com", name: "管理者2", password: PASSWORD, operator_management_access: true)
    login(second)
    patch "/api/admin/admin_users/#{@manager.id}", params: { permissions: { operator_management_access: false } }, headers: HEADERS, as: :json
    assert_response :ok, "allowed while another active manager (second) remains"

    # second is now the last active manager. An invited manager and a disabled manager do not count.
    post "/api/admin/admin_users", params: { name: "招待中", email_address: "pending@example.com",
                                             permissions: { operator_management_access: true } }, headers: HEADERS, as: :json
    assert_response :created
    AdminUser.create!(email_address: "manager3@example.com", name: "無効の管理者", password: PASSWORD,
                      operator_management_access: true, disabled_at: Time.current)
    assert second.reload.last_active_manager?

    get "/api/admin/admin_users/#{second.id}"
    detail = response.parsed_body["admin_user"]
    assert_match "1人だけ", detail["cannot_disable"].join
    assert_match "1人だけ", detail["cannot_remove_management"].join
    post "/api/admin/admin_users/#{second.id}/disable", params: { reason: "テスト" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "1人だけ", response.parsed_body["error"]
    patch "/api/admin/admin_users/#{second.id}", params: { permissions: { operator_management_access: false } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "1人だけ", response.parsed_body["error"]
    assert second.reload.operator_management_access? && second.enabled?

    # The rule itself, for any actor (e.g. a request made on behalf of someone else)
    assert_includes second.management_blockers(actor: @staff, disable: true).join, "1人だけ"
    assert_includes second.management_blockers(actor: @staff, remove_management: true).join, "1人だけ"
    assert_empty second.management_blockers(actor: @staff), "other changes are not blocked"
  end
  # ---- A7: audit records ----
  test "A7: every operation is recorded, with before / after permissions and reasons, never passwords or tokens" do
    login(@manager)
    post "/api/admin/admin_users", params: { name: "新人", email_address: "new@example.com", permissions: { news_management_access: true } },
                                   headers: HEADERS, as: :json
    invitee = AdminUser.find_by!(email_address: "new@example.com")
    post "/api/admin/admin_users/#{invitee.id}/resend_invitation", headers: HEADERS, as: :json
    token = invitee.reload.generate_token_for(:invitation)
    post "/api/admin/password_setup", params: { token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }, headers: HEADERS, as: :json
    patch "/api/admin/admin_users/#{invitee.id}", params: { name: "新人さん", permissions: { news_management_access: false, refund_view_access: true } },
                                                  headers: HEADERS, as: :json
    post "/api/admin/admin_users/#{invitee.id}/disable", params: { reason: "異動" }, headers: HEADERS, as: :json
    post "/api/admin/admin_users/#{invitee.id}/enable", headers: HEADERS, as: :json

    logs = AdminAuditLog.where(target: invitee).order(:id)
    assert_equal %w[invite_admin resend_admin_invitation set_admin_password update_admin_permissions rename_admin disable_admin enable_admin],
                 logs.map(&:action)
    assert_equal invitee.id, logs.find_by(action: "set_admin_password").admin_user_id, "recorded as the invitee themself"
    change = logs.find_by(action: "update_admin_permissions").metadata
    assert_equal({ "before" => [ "news_management_access" ], "after" => [ "refund_view_access" ] }, change)
    assert_equal({ "reason" => "異動" }, logs.find_by(action: "disable_admin").metadata)
    dump = logs.map { |l| l.metadata.to_json }.join
    [ NEW_PASSWORD, token, "password" ].each { |secret| assert_not_includes dump, secret }
  end

  test "invited and disabled operators are not offered as inquiry assignees" do
    invitee = AdminUser.invite!(name: "招待中", email_address: "pending@example.com", permissions: {}, invited_by: @manager)
    disabled = AdminUser.create!(email_address: "gone@example.com", name: "無効", password: PASSWORD, disabled_at: Time.current)
    login(@manager)
    get "/api/admin/operators"
    names = response.parsed_body["operators"].map { |o| o["name"] }
    assert_equal %w[管理者 スタッフ], names
    inquiry = Inquiry.submit!(user: users(:one), category: "other", subject: "質問", body: "本文")
    [ invitee, disabled ].each do |admin|
      patch "/api/admin/inquiries/#{inquiry.id}", params: { assigned_admin_id: admin.id }, headers: HEADERS, as: :json
      assert_response :unprocessable_content
    end
  end

  private
    def login(admin)
      delete "/api/admin/session", headers: HEADERS
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
