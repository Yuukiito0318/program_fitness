require "test_helper"

# Refund request demo (state only). Rules R1-R9 = confirmed rules of the spec / addendum 5章.
# Time is frozen with travel_to so the 72-hour and 5-day windows are deterministic.
class RefundRequestsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 1, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one)
    @seller = users(:two)
    @third = User.create!(email_address: "third@example.com", password: "password", birth_date: "1990-01-01",
                          training_started_on: "2015-01-01", nickname: "第三者")
    @program = @seller.programs.create!(
      title: "脚の日", status: :published, published_at: Time.current, price: 3000,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5, reps: "5", weight: "100kg") ]) ]
    )
    @access = DemoProgramAccess.grant!(user: @buyer, program: @program) # purchase completed at START
    @viewer = AdminUser.create!(email_address: "refund-view@example.com", name: "閲覧のみ", password: PASSWORD, refund_view_access: true)
    @judge = AdminUser.create!(email_address: "refund-judge@example.com", name: "判断者", password: PASSWORD, refund_decision_access: true)
    @nobody = AdminUser.create!(email_address: "refund-none@example.com", name: "権限なし", password: PASSWORD)
  end

  # ---- R1: 購入完了から72時間以内に、理由を入力して申請できる ----
  test "R1: request within 72 hours with a reason; blank / too long reasons are input errors" do
    login_user(@buyer)
    post refund_path, params: { reason: "  " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "返金理由を入力してください" ], response.parsed_body["errors"]["reason"]
    post refund_path, params: { reason: "a" * 1001 }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_match "1000文字以内", response.parsed_body["errors"]["reason"].first
    assert_nil @access.reload.refund_request

    travel 71.hours + 59.minutes
    post refund_path, params: { reason: "内容が説明と違う" }, headers: HEADERS, as: :json
    assert_response :created
    request = @access.reload.refund_request
    assert_equal "seller_reviewing", request.status
    assert_equal Time.current, request.requested_at
    assert_equal %w[requested viewing_suspended], request.events.map(&:action)
  end

  test "R1 boundary: exactly 72 hours after the purchase is still accepted" do
    login_user(@buyer)
    travel 72.hours
    assert_equal @access.refund_deadline_at, Time.current
    get "/api/my/purchases"
    assert response.parsed_body["purchases"].first["refund"]["can_request"]
    post refund_path, params: { reason: "期限ちょうど" }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "R1/R2: after 72 hours the buyer cannot request (button disabled flag and 409)" do
    login_user(@buyer)
    travel 72.hours + 1.minute
    get "/api/my/purchases"
    refund = response.parsed_body["purchases"].first["refund"]
    assert_not refund["window_open"]
    assert_not refund["can_request"]
    post refund_path, params: { reason: "遅れて申請" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_match "72時間", response.parsed_body["error"]
    assert_nil @access.reload.refund_request
  end

  test "same purchase cannot be requested twice" do
    login_user(@buyer)
    post refund_path, params: { reason: "一回目" }, headers: HEADERS, as: :json
    assert_response :created
    post refund_path, params: { reason: "二回目" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal 1, RefundRequest.where(demo_program_access: @access).count
  end

  # ---- R2: 72時間経過後は運営が例外として受け付けられる ----
  test "R2: exception requests after 72h need the decision permission and an exception reason" do
    travel 100.hours
    login_admin(@viewer)
    post "/api/admin/refund_requests", params: { order_number: @access.order_number, reason: "r", exception_reason: "e" }, headers: HEADERS, as: :json
    assert_response :forbidden

    login_admin(@judge)
    post "/api/admin/refund_requests", params: { order_number: "DEMO-NOPE", reason: "r", exception_reason: "e" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    post "/api/admin/refund_requests", params: { order_number: @access.order_number, reason: "不正な転売の疑い", exception_reason: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("exception_reason")
    post "/api/admin/refund_requests", params: { order_number: @access.order_number.downcase, reason: "不正な転売の疑い", exception_reason: "悪質な取引のため個別判断" }, headers: HEADERS, as: :json
    assert_response :created
    request = @access.reload.refund_request
    assert request.exception?
    assert_equal @judge, request.exception_by
    assert_equal %w[exception_registered viewing_suspended], request.events.map(&:action)
    assert AdminAuditLog.exists?(admin_user: @judge, action: "register_refund_exception", target: request)

    # Within 72h, an exception cannot be registered (the buyer applies)
    fresh = DemoProgramAccess.grant!(user: @third, program: @program)
    post "/api/admin/refund_requests", params: { order_number: fresh.order_number, reason: "r", exception_reason: "e" }, headers: HEADERS, as: :json
    assert_response :conflict
  end

  # ---- R3: 申請中は閲覧できない（APIでも本文を返さない） ----
  test "R3: while under review, no API returns the program content and training logs cannot be recorded" do
    log = @buyer.training_logs.build(demo_program_access: @access, trained_on: Date.current)
    log.replace_exercises([ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ])
    log.save!

    login_user(@buyer)
    get purchase_path
    assert response.parsed_body["purchase"]["content"].present?
    assert_equal @access.order_number.last(4), response.parsed_body["purchase"]["watermark"]["order_suffix"]

    post refund_path, params: { reason: "理由" }, headers: HEADERS, as: :json
    assert_response :created

    get purchase_path
    body = response.parsed_body["purchase"]
    assert_not body["viewable"]
    assert_nil body["content"]
    assert_nil body["watermark"]
    assert_match "審査中", body["view_blocked_reason"]
    assert_not_includes response.body, "100kg"

    get "/api/my/training_programs"
    assert_empty response.parsed_body["programs"]
    get "/api/my/training_logs/#{log.id}"
    assert_response :ok
    assert_not response.parsed_body["log"]["program"]["recordable"]
    assert_nil response.parsed_body["log"]["program"]["days"], "the snapshot must not leak through the training log API"
    assert_not_includes response.body, "100kg"
    post "/api/my/training_logs", headers: HEADERS, as: :json,
         params: { training_log: { program_access_id: @access.id, trained_on: Date.current.iso8601, exercises: [ { key: "d1e1", sets: [ { weight: 1, reps: 1 } ] } ] } }
    assert_response :forbidden
  end

  # ---- R4: 販売者は申請を受けてから5日以内に意見・対応申請を送る ----
  test "R4: seller responds within 5 days; blank and repeated responses are refused" do
    request = submit_request!

    login_user(@seller)
    get "/api/my/sales_refund_requests/#{request.id}"
    seller_view = response.parsed_body["refund_request"]
    assert seller_view["can_respond"]
    assert_equal "内容が説明と違う", seller_view["reason"]
    assert_equal (request.requested_at + 5.days).iso8601, seller_view["seller_deadline_at"]
    assert_not_includes response.body, @buyer.email_address
    assert_nil seller_view["buyer"]

    post respond_path(request), params: { seller_opinion: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("seller_opinion")

    travel 4.days + 23.hours
    post respond_path(request), params: { seller_opinion: "説明を追記済みです" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "operator_reviewing", request.reload.status
    assert_equal Time.current, request.seller_responded_at
    post respond_path(request), params: { seller_opinion: "再送" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "説明を追記済みです", request.reload.seller_opinion
  end

  test "R4: after the 5-day deadline the seller can no longer respond" do
    request = submit_request!
    travel 5.days + 1.minute
    login_user(@seller)
    get "/api/my/sales_refund_requests/#{request.id}"
    assert_not response.parsed_body["refund_request"]["can_respond"]
    assert response.parsed_body["refund_request"]["direct_review"]
    post respond_path(request), params: { seller_opinion: "遅れた" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_nil request.reload.seller_opinion
  end

  # ---- 販売者の期限（決定）: 申請時刻から120時間。期限ちょうどは受け付け、過ぎたら運営の直接審査 ----
  test "seller deadline boundary: 119h59m the seller can respond" do
    request = submit_request!
    assert_equal request.requested_at + 120.hours, request.seller_deadline_at
    travel 119.hours + 59.minutes
    login_user(@seller)
    get "/api/my/sales_refund_requests/#{request.id}"
    assert response.parsed_body["refund_request"]["can_respond"]
    post respond_path(request), params: { seller_opinion: "期限前" }, headers: HEADERS, as: :json
    assert_response :ok
  end

  test "seller deadline boundary: exactly 120h the seller can still respond and the operator cannot decide yet" do
    request = submit_request!
    travel 120.hours
    assert_equal request.seller_deadline_at, Time.current

    login_admin(@judge)
    get "/api/admin/refund_requests/#{request.id}"
    detail = response.parsed_body["refund_request"]
    assert_equal "seller_reviewing", detail["status"]
    assert_not detail["direct_review"]
    assert_not detail["seller_deadline_passed"]
    assert_not detail["decidable"]
    get "/api/admin/refund_requests", params: { status: "seller_reviewing" }
    assert_equal [ request.id ], response.parsed_body["refund_requests"].map { |r| r["id"] }
    get "/api/admin/refund_requests", params: { status: "operator_reviewing" }
    assert_empty response.parsed_body["refund_requests"]
    post decision_path(request), params: { decision: "approved", decision_reason: "早すぎる判断" }, headers: HEADERS, as: :json
    assert_response :conflict

    login_user(@seller)
    get "/api/my/sales_refund_requests/#{request.id}"
    assert response.parsed_body["refund_request"]["can_respond"]
    assert_not response.parsed_body["refund_request"]["seller_deadline_passed"]
    post respond_path(request), params: { seller_opinion: "期限ちょうど" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "operator_reviewing", request.reload.status
  end

  test "seller deadline boundary: 120h + 1s the seller is refused and the operator reviews directly" do
    request = submit_request!
    travel 120.hours + 1.second

    login_user(@seller)
    get "/api/my/sales_refund_requests/#{request.id}"
    assert_not response.parsed_body["refund_request"]["can_respond"]
    assert response.parsed_body["refund_request"]["seller_deadline_passed"]
    post respond_path(request), params: { seller_opinion: "1秒遅れ" }, headers: HEADERS, as: :json
    assert_response :conflict

    login_admin(@judge)
    get "/api/admin/refund_requests", params: { status: "operator_reviewing" }
    assert_equal [ request.id ], response.parsed_body["refund_requests"].map { |r| r["id"] }
    get "/api/admin/refund_requests", params: { status: "seller_reviewing" }
    assert_empty response.parsed_body["refund_requests"]
    get "/api/admin/refund_requests/#{request.id}"
    assert response.parsed_body["refund_request"]["direct_review"]
    assert response.parsed_body["refund_request"]["decidable"]
    post decision_path(request), params: { decision: "rejected", decision_reason: "直接審査で却下" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_includes request.reload.events.map(&:action), "operator_direct_review"
  end

  # ---- R5: 販売者が期限内に対応しない場合は運営が直接審査する ----
  test "R5: operator waits during the seller window, then reviews directly after it" do
    request = submit_request!
    login_admin(@judge)
    post decision_path(request), params: { decision: "approved", decision_reason: "x" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_nil request.reload.decided_at

    travel 5.days + 1.minute
    login_admin(@judge) # operator sessions last 12 hours
    get "/api/admin/refund_requests", params: { status: "operator_reviewing" }
    assert_equal [ request.id ], response.parsed_body["refund_requests"].map { |r| r["id"] }
    assert response.parsed_body["refund_requests"].first["direct_review"]
    get "/api/admin/refund_requests/#{request.id}"
    assert response.parsed_body["refund_request"]["decidable"]
    post decision_path(request), params: { decision: "rejected", decision_reason: "規約上の返金理由に当たらない" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_includes request.reload.events.map(&:action), "operator_direct_review"
  end

  # ---- R6 / R8: 運営が承認または却下。デモでは状態だけ（返金完了・デモ） ----
  test "R6/R8: approval needs a valid decision and a reason; approved = refund completed (demo), viewing stays blocked" do
    request = submit_request!
    respond!(request)

    login_admin(@judge)
    post decision_path(request), params: { decision: "maybe", decision_reason: "x" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("decision")
    post decision_path(request), params: { decision: "approved", decision_reason: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("decision_reason")
    assert_nil request.reload.decided_at

    post decision_path(request), params: { decision: "approved", decision_reason: "説明不足を確認" }, headers: HEADERS, as: :json
    assert_response :ok
    request.reload
    assert_equal "refunded", request.status
    assert_equal "approved", request.decision
    assert_equal @judge, request.decided_by
    assert_equal Time.current, request.decided_at
    assert_equal %w[requested viewing_suspended seller_responded approved refund_completed_demo], request.events.map(&:action)
    assert AdminAuditLog.exists?(admin_user: @judge, action: "decide_refund_request", target: request)

    # Invalid transition: an approved request cannot be rejected afterwards
    post decision_path(request), params: { decision: "rejected", decision_reason: "取り消し" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "refunded", request.reload.status
    assert AdminAuditLog.exists?(admin_user: @judge, action: "refund_decision_rejected", target: request)

    # Current handling after approval (not explicitly specified beyond 承認・返金完了時は閲覧停止を確定): stays blocked
    login_user(@buyer)
    get purchase_path
    assert_not response.parsed_body["purchase"]["viewable"]
    assert_nil response.parsed_body["purchase"]["content"]
    assert_equal "refunded", response.parsed_body["purchase"]["refund"]["request"]["status"]
  end

  # ---- R7: 却下後は閲覧権限を回復する ----
  test "R7: rejection restores viewing and recording; a rejected request cannot be approved afterwards" do
    request = submit_request!
    respond!(request)

    login_admin(@judge)
    post decision_path(request), params: { decision: "rejected", decision_reason: "返金理由に当たらない" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "viewing_restored", request.reload.events.last.action
    post decision_path(request), params: { decision: "approved", decision_reason: "やはり承認" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "rejected", request.reload.status

    login_user(@buyer)
    get purchase_path
    assert response.parsed_body["purchase"]["viewable"]
    assert response.parsed_body["purchase"]["content"].present?
    get "/api/my/training_programs"
    assert_equal [ @access.id ], response.parsed_body["programs"].map { |p| p["access_id"] }
  end

  # ---- R9: 運営の操作は権限で制御し、操作履歴に残す ----
  test "R9: operator permissions are enforced on the server and operations are logged" do
    request = submit_request!
    travel 5.days + 1.minute

    get "/api/admin/refund_requests"
    assert_response :unauthorized, "a user login is not an operator login"

    login_admin(@nobody)
    get "/api/admin/refund_requests"
    assert_response :forbidden
    get "/api/admin/refund_requests/#{request.id}"
    assert_response :forbidden
    post decision_path(request), params: { decision: "approved", decision_reason: "x" }, headers: HEADERS, as: :json
    assert_response :forbidden

    login_admin(@viewer)
    get "/api/admin/refund_requests", params: { buyer: "##{@buyer.id}" }
    assert_equal [ request.id ], response.parsed_body["refund_requests"].map { |r| r["id"] }
    assert_nil response.parsed_body["refund_requests"].first["buyer"]["email_address"], "no personal info without permission"
    get "/api/admin/refund_requests/#{request.id}"
    assert_response :ok
    assert_not response.parsed_body["refund_request"]["can_decide"]
    assert AdminAuditLog.exists?(admin_user: @viewer, action: "view_refund_request", target: request)
    post decision_path(request), params: { decision: "approved", decision_reason: "x" }, headers: HEADERS, as: :json
    assert_response :forbidden
    assert AdminAuditLog.exists?(admin_user: @viewer, action: "refund_decision_rejected", target: request)
    assert_nil request.reload.decided_at
  end

  test "other users cannot see or operate on requests that are not theirs" do
    request = submit_request!

    login_user(@third)
    get purchase_path
    assert_response :not_found
    post refund_path, params: { reason: "x" }, headers: HEADERS, as: :json
    assert_response :not_found
    get "/api/my/sales_refund_requests"
    assert_empty response.parsed_body["refund_requests"]
    get "/api/my/sales_refund_requests/#{request.id}"
    assert_response :not_found
    post respond_path(request), params: { seller_opinion: "x" }, headers: HEADERS, as: :json
    assert_response :not_found

    # The buyer is not the seller of the program
    login_user(@buyer)
    get "/api/my/sales_refund_requests/#{request.id}"
    assert_response :not_found
    post respond_path(request), params: { seller_opinion: "x" }, headers: HEADERS, as: :json
    assert_response :not_found
    assert_nil request.reload.seller_opinion
  end

  test "admin list filters by status, program, seller and period; dashboard counts" do
    request = submit_request!
    login_admin(@viewer)
    { { status: "seller_reviewing" } => [ request.id ], { status: "refunded" } => [], { program: "脚" } => [ request.id ],
      { program: "腕" } => [], { seller: @seller.id.to_s } => [ request.id ], { seller: @third.nickname } => [],
      { requested_from: Date.current.iso8601 } => [ request.id ], { requested_to: (Date.current - 1).iso8601 } => [] }.each do |filter, ids|
      get "/api/admin/refund_requests", params: filter
      assert_equal ids, response.parsed_body["refund_requests"].map { |r| r["id"] }, filter.inspect
    end
    get "/api/admin/dashboard"
    assert_equal({ "awaiting_operator" => 0, "awaiting_seller" => 1 }, response.parsed_body["refunds"])
  end

  private
    def purchase_path = "/api/my/purchases/#{@access.id}"
    def refund_path = "/api/my/purchases/#{@access.id}/refund_request"
    def respond_path(request) = "/api/my/sales_refund_requests/#{request.id}/respond"
    def decision_path(request) = "/api/admin/refund_requests/#{request.id}/decision"

    def submit_request!
      login_user(@buyer)
      post refund_path, params: { reason: "内容が説明と違う" }, headers: HEADERS, as: :json
      assert_response :created
      @access.reload.refund_request
    end

    def respond!(request)
      login_user(@seller)
      post respond_path(request), params: { seller_opinion: "説明を追記済みです" }, headers: HEADERS, as: :json
      assert_response :ok
    end

    def login_user(user)
      delete "/api/admin/session", headers: HEADERS
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin(admin)
      delete "/api/session", headers: HEADERS
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
