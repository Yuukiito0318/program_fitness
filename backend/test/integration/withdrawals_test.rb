require "test_helper"

# 退会（本人の退会・運営の退会処理・メモの CSV・保存期間後の削除）: decisions W1-W10 (2026-12-03).
class WithdrawalsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  ADMIN_PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 3, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one)
    @buyer.update!(nickname: "購入者B", email_verified_at: Time.current)
    @seller = User.create!(email_address: "seller-w@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "販売者W", bio: "自己紹介W",
                           email_verified_at: Time.current)
    @program = program_of(@seller, "脚の日")
    @manager = AdminUser.create!(email_address: "w-manager@example.com", name: "退会担当", password: ADMIN_PASSWORD,
                                 user_management_access: true)
    @viewer = AdminUser.create!(email_address: "w-viewer@example.com", name: "閲覧のみ", password: ADMIN_PASSWORD,
                                personal_info_access: true)
  end

  # ---- W1: トレーニングメモの CSV ----
  test "W1: the CSV has a BOM, the columns, one row per exercise, and only the user's own logs" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 2.days.ago)
    login(@buyer)
    record_log(access, "2026-12-01", "体調よし, 睡眠6時間", [ { key: "d1e1", sets: [ { weight: 100, reps: 5 }, { weight: 102.5, reps: 3 } ] },
                                                       { key: "d1e2", sets: [ { weight: 80, reps: 8 } ] } ])
    other = DemoProgramAccess.grant!(user: users(:two), program: @program)
    TrainingLog.new(user: users(:two), demo_program_access: other, trained_on: "2026-12-02", note: "他人のメモ").tap do |log|
      log.replace_exercises([ { key: "d1e1", sets: [ { weight: 60, reps: 10 } ] } ])
      log.save!
    end

    get "/api/my/training_logs/export"
    assert_response :ok
    assert_equal "text/csv; charset=utf-8", response.media_type + "; charset=" + response.charset
    assert_match(/attachment; filename="training-logs-20261203\.csv"/, response.headers["Content-Disposition"])
    body = response.body.dup.force_encoding("UTF-8")
    assert body.start_with?("﻿"), "UTF-8 with a BOM (Excel)"
    lines = body.delete_prefix("﻿").split("\r\n")
    # D4 (2026-12-12): 時間（分）・距離（km）・食事のメモ are appended at the end (empty here)
    assert_equal "実施日,プログラム名,種目名,セット数,重量（kg）,回数,コメント,時間（分）,距離（km）,食事のメモ", lines[0]
    assert_equal [ "2026-12-01,脚の日,スクワット,2,100 / 102.5,5 / 3,\"体調よし, 睡眠6時間\",,,",
                   "2026-12-01,脚の日,ルーマニアンデッドリフト,1,80,8,\"体調よし, 睡眠6時間\",,," ], lines[1..]
    assert_not_includes body, "他人のメモ"
    assert_not_includes body, "60"

    delete "/api/session", headers: HEADERS
    get "/api/my/training_logs/export"
    assert_response :unauthorized
  end

  test "W1: a value that Excel would run as a formula is written as text" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    login(@buyer)
    record_log(access, "2026-12-02", "=HYPERLINK(\"x\")", [ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
    get "/api/my/training_logs/export"
    assert_includes response.body.force_encoding("UTF-8"), "\"'=HYPERLINK(\"\"x\"\")\""
  end

  # ---- W2: 本人の退会 ----
  test "W2: the password is checked again; withdrawal logs out every device and the account cannot log in" do
    login(@buyer)
    other_device = @buyer.sessions.create!(user_agent: "other", ip_address: "127.0.0.2")

    get "/api/my/withdrawal"
    assert_response :ok
    assert response.parsed_body["can_withdraw"]
    assert_equal({ "days" => 365, "label" => "1年" }, response.parsed_body["retention"])

    post "/api/my/withdrawal", params: { password: "wrong" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "パスワードが正しくありません" ], response.parsed_body["errors"]["password"]
    assert_not @buyer.reload.withdrawn?

    post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
    assert_response :ok
    @buyer.reload
    assert @buyer.withdrawn?
    assert_equal "self", @buyer.withdrawal_kind
    assert_nil @buyer.withdrawn_by
    assert_equal 0, @buyer.sessions.count
    assert_not Session.exists?(other_device.id)

    get "/api/session"
    assert_response :unauthorized
    post "/api/session", params: { email_address: @buyer.email_address, password: "password" }, headers: HEADERS, as: :json
    assert_response :unauthorized
    assert_equal "メールアドレスまたはパスワードが正しくありません。", response.parsed_body["error"],
                 "same answer as a wrong password"
  end

  # ---- W3: 返金審査中は退会できない ----
  test "W3: a refund under review blocks the user's withdrawal and the operator's, as buyer and as seller" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    request = RefundRequest.submit_by_buyer!(access: access, reason: "内容が違う")

    [ @buyer, @seller ].each do |user|
      login(user)
      get "/api/my/withdrawal"
      assert_not response.parsed_body["can_withdraw"]
      assert_match "審査中", response.parsed_body["blockers"].join
      post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
      assert_response :conflict
      assert_not user.reload.withdrawn?
      delete "/api/session", headers: HEADERS
    end
    login_admin(@manager)
    post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "販売したプログラムへの返金申請が審査中", response.parsed_body["error"]
    assert_not @seller.reload.withdrawn?

    # Once the review is over (operator_reviewing → decided) the withdrawal goes through
    request.respond_by_seller!(opinion: "説明済み")
    request.decide!(admin: AdminUser.create!(email_address: "judge@example.com", name: "判断", password: ADMIN_PASSWORD,
                                             refund_decision_access: true), decision: "rejected", reason: "理由に当たらない")
    post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :created
    assert @seller.reload.withdrawn?
  end

  # ---- W4: 販売中のプログラムは販売停止 ----
  test "W4: programs on sale are suspended and recorded; other statuses stay; they leave search and the public page" do
    draft = @seller.programs.create!(title: "下書き")
    admin_stopped = program_of(@seller, "運営停止中")
    admin_stopped.admin_suspend!(admin: @manager, reason: "確認中")
    login(@seller)
    get "/api/my/withdrawal"
    assert_equal [ "脚の日" ], response.parsed_body["programs_to_suspend"].map { |p| p["title"] }
    assert_equal 1, response.parsed_body["admin_suspended_programs_count"]

    post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal [ "脚の日" ], response.parsed_body["suspended_programs"]
    assert @program.reload.suspended?
    event = @program.status_events.last
    assert_equal [ "withdrawal", "published", "suspended", @seller.id ], [ event.actor_type, event.from_status, event.to_status, event.user_id ]
    assert draft.reload.draft?
    assert admin_stopped.reload.admin_suspended?

    get "/api/programs"
    assert_not_includes response.parsed_body["programs"].map { |p| p["id"] }, @program.id
    get "/api/programs/#{@program.id}"
    assert_response :not_found
  end

  # ---- W5: 購入者は引き続き閲覧・記録できる ----
  test "W5: buyers keep viewing and recording; the seller is shown as 退会したユーザー" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    UserWithdrawal.new(@seller).call!(kind: "self")

    login(@buyer)
    get "/api/my/purchases/#{access.id}"
    assert_response :ok
    purchase = response.parsed_body["purchase"]
    assert purchase["viewable"]
    assert_equal "スクワット", purchase["content"]["days"][0]["exercises"][0]["name"]
    assert_equal({ "nickname" => "退会したユーザー", "withdrawn" => true, "public_id" => nil }, purchase["seller"])
    assert_not_includes response.body, "販売者W"
    assert_not_includes response.body, @seller.email_address

    record_log(access, "2026-12-03", "", [ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
    assert_equal 1, @buyer.training_logs.count
  end

  # ---- W6: レビューは残り、投稿者は「退会したユーザー」 ----
  test "W6: a withdrawn author's review stays, counts in the average, and shows 退会したユーザー" do
    old_access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    Review.create!(demo_program_access: old_access, program: @program, user: @buyer, rating: 2, body: "退会者のレビュー")
    third = User.create!(email_address: "third-w@example.com", password: "password", birth_date: "1990-01-01",
                         training_started_on: "2015-01-01", nickname: "第三者")
    Review.create!(demo_program_access: DemoProgramAccess.grant!(user: third, program: @program, purchased_at: 11.days.ago),
                   program: @program, user: third, rating: 4, body: "残る人のレビュー")
    UserWithdrawal.new(@buyer).call!(kind: "self")

    get "/api/programs/#{@program.id}/reviews"
    assert_response :ok
    body = response.parsed_body
    assert_equal({ "count" => 2, "average" => 3.0 }, body["summary"])
    withdrawn = body["reviews"].find { |r| r["body"] == "退会者のレビュー" }
    assert_equal [ "退会したユーザー", true ], [ withdrawn["nickname"], withdrawn["author_withdrawn"] ]
    assert_equal [ "第三者", false ], body["reviews"].find { |r| r["body"] == "残る人のレビュー" }.values_at("nickname", "author_withdrawn")
    assert_not_includes response.body, "購入者B"
  end

  test "public APIs never return a withdrawn seller's name, bio or email" do
    # Even if an operator puts the program back on sale, nothing about the person is returned.
    UserWithdrawal.new(@seller).call!(kind: "self")
    @program.update_columns(status: "published")
    get "/api/programs/#{@program.id}"
    assert_response :ok
    assert_equal({ "nickname" => "退会したユーザー", "training_years" => nil, "withdrawn" => true, "bio" => nil, "public_id" => nil },
                 response.parsed_body["program"]["creator"])
    get "/api/programs"
    [ "販売者W", "自己紹介W", @seller.email_address ].each { |text| assert_not_includes response.body, text }
  end

  # ---- W7: 保存期間中は使えない ----
  test "W7: during retention the account cannot log in, reset the password or verify the email" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    reset_token = @buyer.generate_token_for(:password_reset)
    @buyer.update_columns(email_verified_at: nil)
    verify_token = @buyer.generate_token_for(:email_verification)
    login(@buyer)
    record_log(access, "2026-12-02", "メモ", [ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
    post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
    assert_response :ok

    assert_no_enqueued_emails do
      post "/api/password_reset", params: { email_address: @buyer.email_address }, headers: HEADERS, as: :json
    end
    assert_response :ok, "same response as an unknown address"
    patch "/api/password_reset", params: { token: reset_token, password: "new-password-1", password_confirmation: "new-password-1" },
                                 headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal "再設定リンクが無効か、有効期限が切れています。", response.parsed_body["error"]
    post "/api/email_verification", params: { token: verify_token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_nil @buyer.reload.email_verified_at

    # Purchases and logs need a login, which is no longer possible
    get "/api/my/purchases"
    assert_response :unauthorized
    get "/api/my/training_logs"
    assert_response :unauthorized
    post "/api/email_verification/resend", headers: HEADERS
    assert_response :unauthorized
    assert_equal 1, @buyer.training_logs.count, "logs are kept during the retention period"
  end

  # ---- W8: 保存期間後の削除 ----
  test "W8: only users past the retention period are erased; logs are deleted and the records stay; idempotent" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    log = TrainingLog.new(user: @buyer, demo_program_access: access, trained_on: "2026-12-01").tap do |l|
      l.replace_exercises([ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
      l.save!
    end
    review = Review.create!(demo_program_access: access, program: @program, user: @buyer, rating: 5, body: "残るレビュー")
    UserWithdrawal.new(@buyer).call!(kind: "self")      # withdrawn at START
    travel 1.day
    UserWithdrawal.new(@seller).call!(kind: "self")     # withdrawn one day later

    travel_to START + 1.year - 1.minute
    assert_equal 0, WithdrawnUserPurge.run
    assert_not @buyer.reload.personal_data_erased?

    travel 2.minutes
    assert_equal 1, WithdrawnUserPurge.run, "only the buyer (withdrawn a year ago); the seller has a day left"
    @buyer.reload
    assert @buyer.personal_data_erased?
    assert_equal "erased-user-#{@buyer.id}@withdrawn.invalid", @buyer.email_address
    assert_equal [ nil, nil, nil, nil, nil, nil ],
                 [ @buyer.nickname, @buyer.bio, @buyer.birth_date, @buyer.training_started_on, @buyer.email_verified_at,
                   @buyer.identity_verified_demo_at ]
    assert_not @buyer.authenticate("password")
    assert_not TrainingLog.exists?(log.id)
    assert DemoProgramAccess.exists?(access.id), "orders stay"
    assert Review.exists?(review.id), "reviews stay"
    assert_not @seller.reload.personal_data_erased?
    assert_equal "販売者W", @seller.nickname
    assert_equal "退会したユーザー", @buyer.display_nickname

    erased_at = @buyer.personal_data_erased_at
    travel 1.day
    assert_equal 1, WithdrawnUserPurge.run, "the seller's turn"
    assert_equal 0, WithdrawnUserPurge.run, "running again changes nothing"
    assert_equal erased_at, @buyer.reload.personal_data_erased_at
  end

  test "W8: the rake task and the recurring job both run the purge; the retention setting is followed" do
    UserWithdrawal.new(@buyer).call!(kind: "self")
    with_retention(30.days) do
      travel 29.days
      WithdrawnUserPurgeJob.perform_now
      assert_not @buyer.reload.personal_data_erased?
      travel 2.days
      WithdrawnUserPurgeJob.perform_now
      assert @buyer.reload.personal_data_erased?, "erased by the job after 30 days"
    end

    UserWithdrawal.new(@seller).call!(kind: "self")
    travel 1.year + 1.day
    require "rake"
    # Only this task file (execute skips the :environment prerequisite, which is already loaded in tests)
    load Rails.root.join("lib/tasks/withdrawn_users.rake").to_s unless Rake::Task.task_defined?("withdrawn_users:purge")
    out, = capture_io { Rake::Task["withdrawn_users:purge"].execute }
    assert_match "1 人", out
    assert @seller.reload.personal_data_erased?
  end

  test "W8: the recurring schedule runs the purge job (config/recurring.yml)" do
    require "fugit"
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))
    %w[development production].each do |env|
      task = config.dig(env, "purge_withdrawn_users")
      assert_equal "WithdrawnUserPurgeJob", task["class"]
      assert Fugit.parse(task["schedule"]), "the schedule can be parsed: #{task['schedule']}"
    end
    assert_equal :solid_queue, WithdrawnUserPurgeJob.queue_adapter_name.to_sym
  end

  # ---- W9: 同じメールアドレスでの登録 ----
  test "W9: the address cannot be registered during retention (same error as any registered address), then can" do
    taken_error = registration_errors("someone-else@example.com".then { users(:two).email_address })
    UserWithdrawal.new(@buyer).call!(kind: "self")
    assert_equal taken_error, registration_errors(@buyer.email_address)

    travel 1.year + 1.minute
    WithdrawnUserPurge.run
    post "/api/registration", params: { user: registration_params(@buyer.email_address) }, headers: HEADERS, as: :json
    assert_response :created
    assert_not_equal @buyer.id, User.find_by(email_address: "one@example.com").id
  end

  # ---- W10: 運営の退会処理 ----
  test "W10: user management permission, required reason, audit log, email, and the same processing" do
    login_admin(@viewer)
    post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :forbidden
    delete "/api/admin/session", headers: HEADERS

    login(@seller)
    seller_cookie = cookies[:session_id]
    login_admin(@manager)
    post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "  " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "退会処理の理由を入力してください" ], response.parsed_body["errors"]["reason"]

    assert_enqueued_email_with AccountMailer, :account_withdrawn_by_admin,
                               args: ->(args) { args[1] == "規約違反の繰り返し" && args[2] == "seller-w@example.com" } do
      post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "規約違反の繰り返し" }, headers: HEADERS, as: :json
    end
    assert_response :created
    @seller.reload
    assert_equal [ "admin", "規約違反の繰り返し", @manager.id ], [ @seller.withdrawal_kind, @seller.withdrawal_reason, @seller.withdrawn_by_id ]
    assert @program.reload.suspended?
    assert_equal @manager.id, @program.status_events.last.admin_user_id
    log = AdminAuditLog.where(action: "withdraw_user").last
    assert_equal [ @manager.id, @seller ], [ log.admin_user_id, log.target ]
    assert_equal "規約違反の繰り返し", log.metadata["reason"]
    assert_equal 0, @seller.sessions.count
    assert seller_cookie.present?

    post "/api/admin/users/#{@seller.id}/withdrawal", params: { reason: "二重" }, headers: HEADERS, as: :json
    assert_response :conflict
    post "/api/admin/users/#{@seller.id}/suspension", params: { user_reason: "停止" }, headers: HEADERS, as: :json
    assert_response :conflict, "a withdrawn user cannot be suspended"

    get "/api/admin/users/#{@seller.id}"
    detail = response.parsed_body["user"]
    assert_equal "withdrawn", detail["status"]
    assert_equal [ "admin", "規約違反の繰り返し", "退会担当" ], detail["withdrawal"].values_at("kind", "reason", "withdrawn_by")
    get "/api/admin/users", params: { status: "withdrawn" }
    assert_equal [ @seller.id ], response.parsed_body["users"].map { |u| u["id"] }
    get "/api/admin/users", params: { status: "active" }
    assert_not_includes response.parsed_body["users"].map { |u| u["id"] }, @seller.id
  end

  test "W10: the withdrawal email has the reason and the retention period" do
    UserWithdrawal.new(@seller).call!(kind: "admin", admin: @manager, reason: "規約違反")
    mail = AccountMailer.account_withdrawn_by_admin(@seller, "規約違反", "seller-w@example.com")
    assert_equal [ "seller-w@example.com" ], mail.to
    assert_match "退会処理", mail.subject
    text = mail.text_part.body.to_s
    assert_match "規約違反", text
    assert_match "1年保存した後に削除", text
  end

  test "operators see withdrawn users' personal data during retention only with personal_info_access" do
    UserWithdrawal.new(@seller).call!(kind: "self")
    login_admin(@manager)
    get "/api/admin/users/#{@seller.id}"
    assert_nil response.parsed_body["user"]["email_address"]
    delete "/api/admin/session", headers: HEADERS
    login_admin(@viewer)
    get "/api/admin/users/#{@seller.id}"
    assert_equal "seller-w@example.com", response.parsed_body["user"]["email_address"]

    travel 1.year + 1.day
    WithdrawnUserPurge.run
    login_admin(@viewer) # the operator session expired during the year
    get "/api/admin/users/#{@seller.id}"
    user = response.parsed_body["user"]
    assert_equal "erased", user["status"]
    assert_nil user["email_address"], "the placeholder address is not shown"
    assert_nil user["birth_date"]
  end

  private
    def program_of(user, title)
      user.programs.create!(
        title: title, status: :published, published_at: Time.current, price: 3000,
        days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [
          ProgramExercise.new(position: 1, name: "スクワット", sets: 5, reps: "5", weight: "100kg"),
          ProgramExercise.new(position: 2, name: "ルーマニアンデッドリフト", sets: 3, reps: "8", weight: "80kg")
        ]) ]
      )
    end

    def record_log(access, date, note, exercises)
      post "/api/my/training_logs", params: { training_log: { program_access_id: access.id, trained_on: date, note: note,
                                                              exercises: exercises } }, headers: HEADERS, as: :json
      assert_response :created
    end

    def registration_params(email)
      { email_address: email, password: "password-123", password_confirmation: "password-123",
        birth_date: "1995-05-05", training_started_on: "2018-01-01" }
    end

    def registration_errors(email)
      post "/api/registration", params: { user: registration_params(email) }, headers: HEADERS, as: :json
      assert_response :unprocessable_content
      response.parsed_body["errors"]
    end

    def with_retention(period)
      original = Rails.application.config.x.withdrawn_user_retention_period
      Rails.application.config.x.withdrawn_user_retention_period = period
      yield
    ensure
      Rails.application.config.x.withdrawn_user_retention_period = original
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: ADMIN_PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
