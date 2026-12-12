require "test_helper"

# 4-4 非公開・販売停止・公開終了（運営）。
#   非公開   : 検索・公開画面・新規購入から外す / 購入済みの人は閲覧・記録できる / 解除できる（解除後は販売停止中）
#   販売停止 : 検索・公開画面・新規購入から外す / 購入済みの人は閲覧・記録できない（旧「運営停止」）/ 解除できる
#   公開終了 : 検索・公開画面・新規購入から外す / 購入済みの人は閲覧・記録できる / 解除できない
# どの区分でも販売者は操作できず、理由は必須、販売者には画面（通知）とメールで知らせる。
class AdminProgramRestrictionsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    travel_to Time.zone.local(2026, 12, 1, 10, 0, 0)
    @seller = User.create!(email_address: "seller-r@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "販売者R", email_verified_at: Time.current,
                           identity_verified_demo_at: Time.current)
    @buyer = users(:one)
    @buyer.update!(email_verified_at: Time.current, nickname: "購入者R")
    @program = @seller.programs.create!(
      title: "胸の日", description: "内容", target_audience: "中級者", equipment: "バーベル", category: "power",
      duration_value: 4, duration_unit: "week", split_method: "上下分割", price: 3000, status: :published,
      published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "ベンチプレス", sets: 5, reps: "5") ]) ]
    )
    @access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 3.days.ago)
    @admin = AdminUser.create!(email_address: "restrict-admin@example.com", name: "運営R", password: PASSWORD)
  end

  test "非公開: leaves search, public detail and purchase; buyers can still view and record; release returns to 販売停止中" do
    restrict!("hide", reason: "表現の確認中")
    assert @program.reload.admin_hidden?
    assert_left_public_screens

    assert_buyer_can_view_and_record

    assert AdminAuditLog.exists?(admin_user: @admin, action: "admin_hide_program", target: @program)
    event = @program.status_events.last
    assert_equal [ "published", "admin_hidden", "admin", "表現の確認中" ], [ event.from_status, event.to_status, event.actor_type, event.reason ]

    login_admin
    delete suspension_path, params: { reason: "確認済み" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_includes response.parsed_body["message"], "非公開を解除しました"
    assert @program.reload.suspended?
  end

  test "販売停止: buyers can neither view nor record (the former 運営停止); it can be released" do
    restrict!("stop")
    assert @program.reload.admin_suspended?
    assert_left_public_screens

    login_user(@buyer)
    get "/api/my/purchases/#{@access.id}"
    assert_not response.parsed_body["purchase"]["viewable"]
    assert_nil response.parsed_body["purchase"]["content"]
    post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: training_log_params }
    assert_response :forbidden
    assert AdminAuditLog.exists?(admin_user: @admin, action: "admin_suspend_program", target: @program)

    login_admin
    delete suspension_path, params: { reason: "確認済み" }, headers: HEADERS, as: :json
    assert_response :ok
    assert @program.reload.suspended?
  end

  test "公開終了: buyers can still view and record; release is refused and the program stays ended" do
    restrict!("end", reason: "販売者との合意により終了")
    assert @program.reload.admin_ended?
    assert_left_public_screens
    assert_buyer_can_view_and_record
    assert AdminAuditLog.exists?(admin_user: @admin, action: "admin_end_program", target: @program)

    login_admin
    delete suspension_path, params: { reason: "やはり戻したい" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "公開終了のプログラムは解除できません（二度と販売できません）。", response.parsed_body["error"]
    assert @program.reload.admin_ended?
    assert_not AdminAuditLog.exists?(action: "admin_unsuspend_program", target: @program)

    get "/api/admin/programs/#{@program.id}"
    detail = response.parsed_body["program"]
    assert_equal "end", detail["restriction"]
    assert_not detail["can_unsuspend"]
    assert_not detail["can_suspend"]
  end

  test "the seller can operate nothing under any of the three, and ended programs stay in the seller's list" do
    %w[hide stop end].each do |kind|
      program = complete_program(title: "販売者ロック#{kind}")
      restrict!(kind, program: program)
      login_user(@seller)
      base = "/api/my/programs/#{program.id}"
      %w[sale/suspend sale/resume sale/return_to_draft].each do |action|
        post "#{base}/#{action}", headers: HEADERS
        assert_response :conflict, "#{kind} #{action}"
      end
      patch base, params: { program: { title: "改ざん" } }, headers: HEADERS, as: :json
      assert_response :conflict, kind
      delete base, headers: HEADERS
      assert_response :conflict, kind
      assert program.reload.admin_locked?, kind
    end

    get "/api/my/programs"
    titles = response.parsed_body["programs"].map { |p| p["title"] }
    assert_includes titles, "販売者ロックend"
    ended = response.parsed_body["programs"].find { |p| p["title"] == "販売者ロックend" }
    get "/api/my/programs/#{ended['id']}"
    suspension = response.parsed_body["program"]["admin_suspension"]
    assert_equal [ "end", "公開終了", true, false ], suspension.values_at("kind", "label", "buyers_can_view", "releasable")
  end

  test "a reason is required, kinds cannot be switched without releasing, and an unknown kind is refused" do
    login_admin
    post suspension_path, params: { kind: "end", reason: " " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert @program.reload.published?

    post suspension_path, params: { kind: "secret", reason: "理由" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert @program.reload.published?

    post suspension_path, params: { kind: "hide", reason: "理由" }, headers: HEADERS, as: :json
    assert_response :created
    post suspension_path, params: { kind: "end", reason: "理由" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert @program.reload.admin_hidden?
  end

  test "existing 運営停止 data (status admin_suspended) is treated as 販売停止 without any data change" do
    legacy = complete_program(title: "以前の運営停止")
    legacy.update_columns(status: "admin_suspended")
    legacy.status_events.create!(from_status: "published", to_status: "admin_suspended", actor_type: "admin",
                                 admin_user: @admin, reason: "以前の理由")

    assert_equal "stop", legacy.reload.admin_restriction_kind
    assert_equal "販売停止（運営）", legacy.status_label
    login_admin
    get "/api/admin/programs/#{legacy.id}"
    detail = response.parsed_body["program"]
    assert_equal "stop", detail["restriction"]
    assert detail["can_unsuspend"]

    login_user(@seller)
    get "/api/my/programs/#{legacy.id}"
    suspension = response.parsed_body["program"]["admin_suspension"]
    assert_equal [ "stop", "販売停止", "以前の理由" ], suspension.values_at("kind", "label", "reason")
  end

  test "each kind notifies the seller on the screen and by email with the kind and the reason" do
    expected = {
      "hide" => [ "program_admin_hidden", "非公開" ],
      "stop" => [ "program_admin_suspended", "販売停止" ],
      "end" => [ "program_admin_ended", "公開終了" ]
    }
    expected.each do |kind, (notification_kind, label)|
      program = complete_program(title: "通知#{kind}")
      perform_enqueued_jobs { restrict!(kind, program: program, reason: "理由#{kind}") }
      mail = ActionMailer::Base.deliveries.last
      assert_equal [ @seller.email_address ], mail.to
      assert_includes mail.subject, label
      text = mail.text_part.decoded
      assert_includes text, "通知#{kind}"
      assert_includes text, "理由#{kind}"
      assert_not_includes mail.body.encoded, @buyer.email_address
      assert_includes text, "再び販売することはできません" if kind == "end"

      notification = @seller.notifications.order(:id).last
      assert_equal notification_kind, notification.kind
      assert_includes notification.title, label
    end

    hidden = Program.find_by!(title: "通知hide")
    login_admin
    perform_enqueued_jobs do
      delete "/api/admin/programs/#{hidden.id}/suspension", params: { reason: "解除" }, headers: HEADERS, as: :json
    end
    assert_response :ok
    assert_includes ActionMailer::Base.deliveries.last.subject, "解除"
    assert_equal "program_admin_unsuspended", @seller.notifications.order(:id).last.kind
  end

  private
    def suspension_path(program = @program) = "/api/admin/programs/#{program.id}/suspension"

    def restrict!(kind, program: @program, reason: "規約違反")
      login_admin
      post suspension_path(program), params: { kind: kind, reason: reason }, headers: HEADERS, as: :json
      assert_response :created
    end

    def assert_left_public_screens
      assert_not_includes Program.search({}), @program
      get "/api/programs/#{@program.id}"
      assert_response :not_found
      other = User.create!(email_address: "late-#{SecureRandom.hex(3)}@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", email_verified_at: Time.current)
      login_user(other)
      post "/api/my/demo_orders", params: { demo_order: { program_id: @program.id, payment_method: "card" } }, headers: HEADERS, as: :json
      assert_response :not_found
    end

    def assert_buyer_can_view_and_record
      login_user(@buyer)
      get "/api/my/purchases/#{@access.id}"
      purchase = response.parsed_body["purchase"]
      assert purchase["viewable"]
      assert_includes response.body, "ベンチプレス"
      get "/api/my/training_programs"
      assert_equal [ @access.id ], response.parsed_body["programs"].map { |p| p["access_id"] }
      post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: training_log_params }
      assert_response :created
    end

    def training_log_params
      { program_access_id: @access.id, trained_on: Date.current.iso8601, exercises: [ { key: "d1e1", sets: [ { weight: 60, reps: 5 } ] } ] }
    end

    def complete_program(title:)
      @seller.programs.create!(
        title: title, description: "内容", target_audience: "中級者", equipment: "なし", category: "balance",
        duration_value: 2, duration_unit: "week", split_method: "全身", price: 2000, status: :published,
        published_at: 2.days.ago,
        days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "腕立て", sets: 3) ]) ]
      )
    end

    def login_user(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin
      post "/api/admin/session", params: { email_address: @admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
