require "test_helper"

# 運営者のパスワード変更・再設定（P1-P5）、操作履歴の詳細の閲覧の記録（P6）、お知らせの配信取り消し（P7）。
class AdminPasswordsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  NEW_PASSWORD = "brand-new-password-9"
  START = Time.zone.local(2026, 12, 7, 10, 0, 0)

  setup do
    travel_to START
    @manager = AdminUser.create!(email_address: "manager@example.com", name: "管理者", password: PASSWORD, operator_management_access: true)
    @staff = AdminUser.create!(email_address: "staff@example.com", name: "スタッフ", password: PASSWORD)
  end

  # ---- P1 / P5: own password ----
  test "P1/P5: an operator changes their own password; other sessions end, this one stays" do
    login(@staff)
    other_cookie = cookies[:admin_session_id]
    login(@staff) # this screen's session
    patch "/api/admin/password", params: { current_password: "wrong-password", password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
                                 headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("current_password")
    patch "/api/admin/password", params: { current_password: PASSWORD, password: "short", password_confirmation: "short" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("password")
    patch "/api/admin/password", params: { current_password: PASSWORD, password: NEW_PASSWORD, password_confirmation: "mismatch-pass-123" },
                                 headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("password_confirmation")

    patch "/api/admin/password", params: { current_password: PASSWORD, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
                                 headers: HEADERS, as: :json
    assert_response :ok
    get "/api/admin/session"
    assert_response :ok, "the session that changed the password stays logged in"
    assert_equal 1, @staff.admin_sessions.count

    current = cookies[:admin_session_id]
    cookies[:admin_session_id] = other_cookie
    get "/api/admin/session"
    assert_response :unauthorized, "the other device's session ended"
    cookies[:admin_session_id] = current

    delete "/api/admin/session", headers: HEADERS
    post "/api/admin/session", params: { email_address: @staff.email_address, password: PASSWORD }, headers: HEADERS, as: :json
    assert_response :unauthorized
    post "/api/admin/session", params: { email_address: @staff.email_address, password: NEW_PASSWORD }, headers: HEADERS, as: :json
    assert_response :created
  end

  # ---- P2 / P5: reset email from an operator manager ----
  test "P2/P5: a manager sends a reset email; the link sets a new password once, and every session ends" do
    login(@staff)
    staff_cookie = cookies[:admin_session_id]
    login(@manager)
    assert_enqueued_email_with AdminMailer, :password_reset, args: ->(args) { args.first == @staff } do
      post "/api/admin/admin_users/#{@staff.id}/send_password_reset", headers: HEADERS, as: :json
    end
    assert_response :ok
    mail = AdminMailer.password_reset(@staff.reload)
    text = mail.text_part.body.to_s
    token = CGI.unescape(text[%r{/admin/reset-password\?token=(\S+)}, 1])
    assert_match "2026年12月8日 10:00 まで（24時間）", text
    assert_match "心当たりがない場合は、運営の管理者に連絡してください。", text

    post "/api/admin/password_reset/verify", params: { token: token }, headers: HEADERS, as: :json
    assert_response :ok
    post "/api/admin/password_reset", params: { token: token, password: "short", password_confirmation: "short" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    post "/api/admin/password_reset", params: { token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal 0, @staff.reload.admin_sessions.count, "every session ended"
    cookies[:admin_session_id] = staff_cookie
    get "/api/admin/session"
    assert_response :unauthorized

    post "/api/admin/password_reset", params: { token: token, password: "another-password-1", password_confirmation: "another-password-1" },
                                      headers: HEADERS, as: :json
    assert_response :unprocessable_content, "the link is used up"
    post "/api/admin/session", params: { email_address: @staff.email_address, password: NEW_PASSWORD }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "P2: expired links and links from before a re-send do not work; only managers can send" do
    login(@staff)
    post "/api/admin/admin_users/#{@manager.id}/send_password_reset", headers: HEADERS, as: :json
    assert_response :forbidden

    login(@manager)
    post "/api/admin/admin_users/#{@staff.id}/send_password_reset", headers: HEADERS, as: :json
    old_token = @staff.reload.generate_token_for(:password_reset)
    travel 1.minute
    post "/api/admin/admin_users/#{@staff.id}/send_password_reset", headers: HEADERS, as: :json
    post "/api/admin/password_reset/verify", params: { token: old_token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content, "the link from before the re-send is invalid"

    new_token = @staff.reload.generate_token_for(:password_reset)
    travel 24.hours + 1.minute
    post "/api/admin/password_reset", params: { token: new_token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD },
                                      headers: HEADERS, as: :json
    assert_response :unprocessable_content, "expired"
    assert @staff.reload.authenticate(PASSWORD)

    # The invitation token cannot be used as a reset token
    invited = AdminUser.invite!(name: "招待中", email_address: "invited@example.com", permissions: {}, invited_by: @manager)
    post "/api/admin/password_reset/verify", params: { token: invited.generate_token_for(:invitation) }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
  end

  # ---- P3 ----
  test "P3: no reset email for disabled or invited operators, or for oneself" do
    disabled = AdminUser.create!(email_address: "gone@example.com", name: "無効", password: PASSWORD, disabled_at: Time.current)
    invited = AdminUser.invite!(name: "招待中", email_address: "invited@example.com", permissions: {}, invited_by: @manager)
    login(@manager)
    { disabled => "無効になっている運営者には送れません。", invited => "招待中（パスワード未設定）の運営者には送れません。招待の再送を使ってください。",
      @manager => "自分自身には送れません。パスワードの変更から変更してください。" }.each do |target, message|
      assert_no_enqueued_emails do
        post "/api/admin/admin_users/#{target.id}/send_password_reset", headers: HEADERS, as: :json
      end
      assert_response :conflict
      assert_equal message, response.parsed_body["error"]
      get "/api/admin/admin_users/#{target.id}"
      assert_equal [ message ], response.parsed_body["admin_user"]["cannot_send_password_reset"]
    end
    assert_nil disabled.reload.password_reset_sent_at
  end

  # ---- P4 / P6 ----
  test "P4/P6: password operations and audit log detail views are recorded without passwords or tokens; list views are not" do
    login(@manager)
    post "/api/admin/admin_users/#{@staff.id}/send_password_reset", headers: HEADERS, as: :json
    token = @staff.reload.generate_token_for(:password_reset)
    post "/api/admin/password_reset", params: { token: token, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }, headers: HEADERS, as: :json
    patch "/api/admin/password", params: { current_password: PASSWORD, password: "manager-new-pass-1", password_confirmation: "manager-new-pass-1" },
                                 headers: HEADERS, as: :json
    assert_response :ok

    sent = AdminAuditLog.find_by!(action: "send_admin_password_reset")
    assert_equal [ @manager.id, @staff ], [ sent.admin_user_id, sent.target ]
    reset = AdminAuditLog.find_by!(action: "reset_admin_password")
    assert_equal [ @staff.id, @staff ], [ reset.admin_user_id, reset.target ], "recorded as the operator themself"
    changed = AdminAuditLog.find_by!(action: "change_admin_password")
    assert_equal [ @manager.id, @manager ], [ changed.admin_user_id, changed.target ]

    before = AdminAuditLog.count
    get "/api/admin/audit_logs"
    assert_equal before, AdminAuditLog.count, "opening the list is not recorded"
    get "/api/admin/audit_logs/#{sent.id}"
    assert_response :ok
    view = AdminAuditLog.order(:id).last
    assert_equal [ "view_audit_log", @manager.id, sent ], [ view.action, view.admin_user_id, view.target ]

    dump = AdminAuditLog.all.map { |l| l.metadata.to_json }.join
    [ NEW_PASSWORD, "manager-new-pass-1", PASSWORD, token ].each { |secret| assert_not_includes dump, secret }
  end

  # ---- P7 ----
  test "P7: retracting removes an announcement from every list and unread count; it cannot be edited, republished or retracted twice" do
    announcement = Announcement.create!(title: "メンテナンス", body: "本文", created_by: @staff, updated_by: @staff).tap { |a| a.publish!(@staff) }
    user = users(:one)
    post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
    get "/api/my/notifications/unread_count"
    assert_equal 1, response.parsed_body["unread_count"]

    login(@staff) # N6: any enabled operator
    delete "/api/admin/announcements/#{announcement.id}/publication", params: { reason: " " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("reason")
    delete "/api/admin/announcements/#{announcement.id}/publication", params: { reason: "日程が変わったため" }, headers: HEADERS, as: :json
    assert_response :ok
    get "/api/admin/announcements/#{announcement.id}"
    detail = response.parsed_body["announcement"]
    assert_equal [ "retracted", "取り消し済み", "スタッフ", "日程が変わったため" ],
                 detail.values_at("status", "status_label", "retracted_by", "retraction_reason")
    assert detail["retracted_at"].present?

    delete "/api/admin/announcements/#{announcement.id}/publication", params: { reason: "二重" }, headers: HEADERS, as: :json
    assert_response :conflict
    patch "/api/admin/announcements/#{announcement.id}", params: { title: "編集" }, headers: HEADERS, as: :json
    assert_response :conflict
    post "/api/admin/announcements/#{announcement.id}/publication", headers: HEADERS, as: :json
    assert_response :conflict
    log = AdminAuditLog.find_by!(action: "retract_announcement")
    assert_equal({ "title" => "メンテナンス", "reason" => "日程が変わったため" }, log.metadata)

    post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
    get "/api/my/notifications"
    assert_empty response.parsed_body["items"]
    assert_equal 0, response.parsed_body["unread_count"]
    get "/api/my/announcements/#{announcement.id}"
    assert_response :not_found
  end

  test "P7: a draft cannot be retracted" do
    draft = Announcement.create!(title: "下書き", body: "本文", created_by: @staff, updated_by: @staff)
    login(@staff)
    delete "/api/admin/announcements/#{draft.id}/publication", params: { reason: "不要" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert draft.reload.draft?
  end

  private
    def login(admin, password: PASSWORD)
      delete "/api/admin/session", headers: HEADERS
      post "/api/admin/session", params: { email_address: admin.email_address, password: password }, headers: HEADERS, as: :json
      assert_response :created
    end
end
