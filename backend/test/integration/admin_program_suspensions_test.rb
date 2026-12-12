require "test_helper"

# Operator product management: list / detail, operator restriction (非公開・販売停止・公開終了。旧「運営停止」は販売停止) and release (decisions M1-M8).
class AdminProgramSuspensionsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    travel_to Time.zone.local(2026, 12, 1, 10, 0, 0)
    @seller = User.create!(email_address: "seller-m@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "販売者M", email_verified_at: Time.current,
                           identity_verified_demo_at: Time.current)
    @buyer = users(:one)
    @buyer.update!(email_verified_at: Time.current, nickname: "購入者B")
    @program = @seller.programs.create!(
      title: "脚の日", description: "内容", target_audience: "中級者", equipment: "バーベル", category: "power",
      duration_value: 4, duration_unit: "week", split_method: "上下分割", price: 3000, status: :published,
      published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5, reps: "5") ]) ]
    )
    @access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    @admin = AdminUser.create!(email_address: "products-admin@example.com", name: "運営P", password: PASSWORD)
    @admin_pi = AdminUser.create!(email_address: "products-pi@example.com", name: "運営PI", password: PASSWORD, personal_info_access: true)
  end

  # ---- M1 / M2 ----
  test "M1/M2: on-sale and suspended programs can be suspended with a reason; drafts and suspended-by-operator cannot" do
    login_admin(@admin)
    post suspension_path, params: { reason: "  " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("reason")
    assert @program.reload.published?

    post suspension_path, params: { reason: "著作権侵害の疑い" }, headers: HEADERS, as: :json
    assert_response :created
    assert @program.reload.admin_suspended?
    post suspension_path, params: { reason: "二回目" }, headers: HEADERS, as: :json
    assert_response :conflict, "already suspended by an operator"

    suspended = complete_program(@seller, status: :suspended)
    post "/api/admin/programs/#{suspended.id}/suspension", params: { reason: "理由" }, headers: HEADERS, as: :json
    assert_response :created

    draft = complete_program(@seller, status: :draft)
    post "/api/admin/programs/#{draft.id}/suspension", params: { reason: "理由" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert draft.reload.draft?
  end

  test "M2: a program suspended by an operator leaves search, public detail, favorites, public reviews and purchase" do
    suspend!
    assert_not_includes Program.search({}), @program
    get "/api/programs/#{@program.id}"
    assert_response :not_found
    get "/api/programs/#{@program.id}/reviews"
    assert_response :not_found

    other = User.create!(email_address: "late-m@example.com", password: "password", birth_date: "1990-01-01",
                         training_started_on: "2015-01-01", email_verified_at: Time.current)
    login_user(other)
    post "/api/my/favorites", params: { program_id: @program.id }, headers: HEADERS, as: :json
    assert_response :not_found
    post "/api/my/demo_orders", params: { demo_order: { program_id: @program.id, payment_method: "card" } }, headers: HEADERS, as: :json
    assert_response :not_found
  end

  # ---- M3 / M4 / M5 ----
  test "M3: existing buyers cannot view, record or review while suspended; the order stays and no reason is shown" do
    log = @buyer.training_logs.build(demo_program_access: @access, trained_on: Date.current)
    log.replace_exercises([ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
    log.save!
    post_review!(rating: 4, body: "停止前のレビュー")
    suspend!(reason: "秘密の停止理由")

    login_user(@buyer)
    get "/api/my/purchases"
    row = response.parsed_body["purchases"].sole
    assert_not row["viewable"]
    assert_equal "運営により公開が停止されたため閲覧できません。", row["view_blocked_reason"]
    get "/api/my/purchases/#{@access.id}"
    body = response.parsed_body["purchase"]
    assert_nil body["content"]
    assert_equal "運営により公開が停止されたため閲覧できません。", body["view_blocked_reason"]
    assert_not_includes response.body, "秘密の停止理由"
    assert_not_includes response.body, "スクワット"

    get "/api/my/training_programs"
    assert_empty response.parsed_body["programs"]
    get "/api/my/training_logs/#{log.id}"
    assert_nil response.parsed_body["log"]["program"]["days"]
    assert_not response.parsed_body["log"]["program"]["recordable"]
    post "/api/my/training_logs", headers: HEADERS, as: :json,
         params: { training_log: { program_access_id: @access.id, trained_on: Date.current.iso8601, exercises: [ { key: "d1e1", sets: [ { weight: 1, reps: 1 } ] } ] } }
    assert_response :forbidden
    patch "/api/my/training_logs/#{log.id}", params: { training_log: { note: "x" } }, headers: HEADERS, as: :json
    assert_response :forbidden

    get "/api/my/purchases/#{@access.id}/review"
    state = response.parsed_body["review_state"]
    assert_not state["can_edit"]
    patch "/api/my/purchases/#{@access.id}/review", params: { review: { rating: 1, body: "停止中の編集" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "admin_suspended", response.parsed_body["code"]
    assert_equal "停止前のレビュー", Review.sole.body
  end

  test "M4: suspension creates or changes no refund request and no demo order" do
    assert_no_difference -> { RefundRequest.count } do
      assert_no_difference -> { DemoProgramAccess.count } do
        suspend!
      end
    end
    assert_nil @access.reload.refund_request
    assert_nil @access.revoked_at
  end

  test "M5: release returns to 販売停止中 with a required reason, and buyers can view and record again" do
    suspend!
    delete suspension_path, params: { reason: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("reason")
    assert @program.reload.admin_suspended?

    delete suspension_path, params: { reason: "確認の結果、問題なし" }, headers: HEADERS, as: :json
    assert_response :ok
    assert @program.reload.suspended?
    delete suspension_path, params: { reason: "二回目" }, headers: HEADERS, as: :json
    assert_response :conflict

    login_user(@buyer)
    get "/api/my/purchases/#{@access.id}"
    assert response.parsed_body["purchase"]["viewable"]
    assert response.parsed_body["purchase"]["content"].present?
    get "/api/my/training_programs"
    assert_equal [ @access.id ], response.parsed_body["programs"].map { |p| p["access_id"] }

    # The seller decides whether to resume (seller conditions are checked as before)
    login_user(@seller)
    post "/api/my/programs/#{@program.id}/sale/resume", headers: HEADERS
    assert_response :ok
    assert @program.reload.published?
  end

  # ---- M6 ----
  test "M6: while suspended by an operator, the seller cannot resume, return to draft, edit or delete; reason and time are shown" do
    no_buyers = complete_program(@seller, status: :published)
    login_admin(@admin)
    post "/api/admin/programs/#{no_buyers.id}/suspension", params: { reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :created

    login_user(@seller)
    base = "/api/my/programs/#{no_buyers.id}"
    %w[resume suspend return_to_draft].each do |action|
      post "#{base}/sale/#{action}", headers: HEADERS
      assert_response :conflict, action
    end
    post "#{base}/sale", params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :conflict
    patch base, params: { program: { title: "改ざん" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "運営により販売停止", response.parsed_body["error"]
    delete base, headers: HEADERS
    assert_response :conflict
    assert no_buyers.reload.admin_suspended?

    get base
    program = response.parsed_body["program"]
    assert_equal "規約違反", program["admin_suspension"]["reason"]
    assert_equal Time.current.iso8601, program["admin_suspension"]["suspended_at"]
    assert_not program["can_return_to_draft"]
    assert_not program["can_resume"]
    assert_not program["can_edit"]
    get "/api/my/programs"
    assert_equal "規約違反", response.parsed_body["programs"].find { |p| p["id"] == no_buyers.id }["admin_suspension"]["reason"]
  end

  # ---- M7 ----
  test "M7: the seller is emailed on suspension and release, without buyer information" do
    login_admin(@admin)
    perform_enqueued_jobs do
      post suspension_path, params: { reason: "不適切な表現" }, headers: HEADERS, as: :json
    end
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ @seller.email_address ], mail.to
    text = mail.text_part.decoded
    assert_includes text, "脚の日"
    assert_includes text, "不適切な表現"
    assert_includes text, "/my/programs/#{@program.id}"
    [ @buyer.email_address, @buyer.nickname, @access.order_number, "運営P" ].each { |s| assert_not_includes mail.body.encoded, s }

    perform_enqueued_jobs do
      delete suspension_path, params: { reason: "解除" }, headers: HEADERS, as: :json
    end
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ @seller.email_address ], mail.to
    assert_includes mail.subject, "解除"
    assert_not_includes mail.body.encoded, @buyer.email_address
  end

  # ---- M8 ----
  test "M8: enabled operators only; personal information only with personal_info_access" do
    get "/api/admin/programs"
    assert_response :unauthorized
    login_user(@buyer)
    get "/api/admin/programs"
    assert_response :unauthorized
    post suspension_path, params: { reason: "x" }, headers: HEADERS, as: :json
    assert_response :unauthorized

    login_admin(@admin)
    get "/api/admin/programs/#{@program.id}"
    assert_response :ok
    assert_nil response.parsed_body["program"]["seller"]["email_address"]
    assert_not_includes response.body, @seller.email_address
    assert_equal({ "personal_info" => false }, AdminAuditLog.where(action: "view_program").last.metadata)
    get "/api/admin/programs", params: { seller: @seller.email_address }
    assert_empty response.parsed_body["programs"]

    login_admin(@admin_pi)
    get "/api/admin/programs/#{@program.id}"
    assert_equal @seller.email_address, response.parsed_body["program"]["seller"]["email_address"]

    # An operator disabled while logged in is refused on the next request
    login_admin(@admin)
    @admin.update!(disabled_at: Time.current)
    get "/api/admin/programs"
    assert_response :unauthorized
    post suspension_path, params: { reason: "x" }, headers: HEADERS, as: :json
    assert_response :unauthorized
    assert @program.reload.published?
  end

  test "list excludes drafts, filters work, and detail returns content, buyers and history; changes are recorded" do
    draft = complete_program(@seller, status: :draft, title: "下書きの腕")
    suspended = complete_program(@seller, status: :suspended, title: "停止中の背中", price: 500)
    suspend!(reason: "記録される理由")

    login_admin(@admin)
    get "/api/admin/programs"
    ids = response.parsed_body["programs"].map { |p| p["id"] }
    assert_not_includes ids, draft.id
    assert_equal [ suspended.id, @program.id ].sort, ids.sort
    {
      { q: "脚" } => [ @program.id ], { status: "admin_suspended" } => [ @program.id ], { status: "suspended" } => [ suspended.id ],
      { status: "draft" } => [ suspended.id, @program.id ], { price_max: 1000 } => [ suspended.id ], { price_min: 1000 } => [ @program.id ],
      { seller: "##{@seller.id}" } => [ suspended.id, @program.id ], { seller: "購入者" } => [], { seller_id: @seller.id } => [ suspended.id, @program.id ],
      { created_from: Date.current.iso8601 } => [ suspended.id, @program.id ], { created_to: (Date.current - 1).iso8601 } => [],
      { published_from: Date.current.iso8601 } => [ @program.id ]
    }.each do |filter, expected|
      get "/api/admin/programs", params: filter
      assert_equal expected.sort, response.parsed_body["programs"].map { |p| p["id"] }.sort, filter.inspect
    end

    get "/api/admin/programs/#{draft.id}"
    assert_response :not_found
    get "/api/admin/programs/#{@program.id}"
    detail = response.parsed_body["program"]
    assert_equal 1, detail["buyers_count"]
    assert_equal "スクワット", detail["days"].first["exercises"].first["name"]
    assert detail["can_unsuspend"]
    event = detail["history"].last
    assert_equal [ "published", "admin_suspended", "運営：運営P", "記録される理由" ], event.values_at("from", "to", "actor", "reason")
    assert AdminAuditLog.exists?(admin_user: @admin, action: "admin_suspend_program", target: @program)
    assert AdminAuditLog.exists?(admin_user: @admin, action: "view_program", target: @program)
    recorded = @program.status_events.last
    assert_equal [ "admin", @admin.id, "記録される理由" ], [ recorded.actor_type, recorded.admin_user_id, recorded.reason ]

    get "/api/admin/orders", params: { program_id: @program.id }
    order = response.parsed_body["orders"].sole
    assert_equal "blocked_admin_suspended", order["viewing_state"]
  end

  test "dev commands cannot change a program suspended by an operator" do
    suspend!
    assert_raises(Program::InvalidTransition) { @program.reload.change_status_by_dev_command!("published") }
    assert_raises(Program::InvalidTransition) { @program.reload.change_status_by_dev_command!("draft", published_at: nil) }
    assert @program.reload.admin_suspended?
  end

  private
    def suspension_path = "/api/admin/programs/#{@program.id}/suspension"

    def suspend!(reason: "規約違反")
      login_admin(@admin)
      post suspension_path, params: { reason: reason }, headers: HEADERS, as: :json
      assert_response :created
    end

    def post_review!(rating:, body:)
      login_user(@buyer)
      post "/api/my/purchases/#{@access.id}/review", params: { review: { rating: rating, body: body } }, headers: HEADERS, as: :json
      assert_response :created
    end

    def complete_program(user, status:, title: "別のプログラム", price: 3000)
      user.programs.create!(
        title: title, description: "内容", target_audience: "中級者", equipment: "なし", category: "balance",
        duration_value: 2, duration_unit: "week", split_method: "全身", price: price, status: status,
        published_at: status == :draft ? nil : 2.days.ago,
        days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "腕立て", sets: 3) ]) ]
      )
    end

    def login_user(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
