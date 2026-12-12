require "test_helper"

# Operator purchase / sales history (demo orders). Read only.
class AdminOrdersTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 1, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one)
    @buyer.update!(nickname: "購入太郎")
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    @program = @seller.programs.create!(
      title: "脚の日", status: :published, published_at: Time.current, price: 3000, category: "power",
      duration_value: 4, duration_unit: "week", split_method: "上下分割",
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5) ]) ]
    )
    @other_program = @seller.programs.create!(title: "腕の日", status: :published, published_at: Time.current, price: 500)
    @order = DemoProgramAccess.grant!(user: @buyer, program: @program, payment_method: "card", purchased_at: 2.days.ago)
    @konbini = DemoProgramAccess.grant!(user: @buyer, program: @other_program, payment_method: "konbini", purchased_at: 1.hour.ago)
    @plain = AdminUser.create!(email_address: "orders-plain@example.com", name: "一般運営", password: PASSWORD)
    @personal = AdminUser.create!(email_address: "orders-pi@example.com", name: "個人情報可", password: PASSWORD,
                                  personal_info_access: true, refund_view_access: true)
  end

  test "enabled operators can list and view; guests, users and disabled operators cannot" do
    get "/api/admin/orders"
    assert_response :unauthorized

    login_user(@buyer)
    get "/api/admin/orders"
    assert_response :unauthorized

    login_admin(@plain)
    get "/api/admin/orders"
    assert_response :ok
    assert_equal [ @konbini.id, @order.id ], response.parsed_body["orders"].map { |o| o["id"] }, "newest purchase first"
    row = response.parsed_body["orders"].last
    assert_equal({ "order_number" => @order.order_number, "program_title" => "脚の日", "price" => 3000,
                   "payment_method_label" => "クレジットカード（デモ）", "viewing_state" => "viewable", "refund" => nil },
                 row.slice("order_number", "program_title", "price", "payment_method_label", "viewing_state", "refund"))
    assert_not row.key?("platform_fee")
    assert_not row.key?("seller_share")

    get "/api/admin/orders/#{@order.id}"
    assert_response :ok
    assert AdminAuditLog.exists?(admin_user: @plain, action: "view_order", target: @order)
    assert_equal({ "personal_info" => false }, AdminAuditLog.where(action: "view_order").last.metadata)

    @plain.update!(disabled_at: Time.current)
    get "/api/admin/orders"
    assert_response :unauthorized
    get "/api/admin/orders/#{@order.id}"
    assert_response :unauthorized
  end

  test "personal information is returned and searchable only with personal_info_access" do
    login_admin(@plain)
    get "/api/admin/orders/#{@order.id}"
    assert_not_includes response.body, @buyer.email_address
    assert_not_includes response.body, @seller.email_address
    assert_nil response.parsed_body["order"]["buyer"]["email_address"]
    assert_not response.parsed_body["order"]["personal_info_visible"]
    get "/api/admin/orders", params: { buyer: @buyer.email_address }
    assert_empty response.parsed_body["orders"], "email search is not allowed without the permission"
    get "/api/admin/orders"
    assert_not_includes response.body, @buyer.email_address

    login_admin(@personal)
    get "/api/admin/orders/#{@order.id}"
    assert_equal @buyer.email_address, response.parsed_body["order"]["buyer"]["email_address"]
    assert_equal @seller.email_address, response.parsed_body["order"]["seller"]["email_address"]
    assert_equal({ "personal_info" => true }, AdminAuditLog.where(admin_user: @personal, action: "view_order").last.metadata)
    get "/api/admin/orders", params: { buyer: @buyer.email_address }
    assert_equal [ @konbini.id, @order.id ], response.parsed_body["orders"].map { |o| o["id"] }
  end

  test "search and filters" do
    request = RefundRequest.submit_by_buyer!(access: @order, reason: "理由")
    login_admin(@plain)
    {
      { order_number: @order.order_number.last(6).downcase } => [ @order.id ],
      { program: "脚" } => [ @order.id ],
      { program: "背中" } => [],
      { buyer: "購入" } => [ @konbini.id, @order.id ],
      { seller: "花子" } => [ @konbini.id, @order.id ],
      { seller: "購入" } => [],
      { buyer_id: @buyer.id } => [ @konbini.id, @order.id ],
      { seller_id: @buyer.id } => [],
      { purchased_from: Date.current.iso8601 } => [ @konbini.id ],
      { purchased_to: (Date.current - 1).iso8601 } => [ @order.id ],
      { payment_method: "konbini" } => [ @konbini.id ],
      { refund: "none" } => [ @konbini.id ],
      { refund: "seller_reviewing" } => [ @order.id ],
      { refund: "operator_reviewing" } => [],
      { refund: "refunded" } => []
    }.each do |filter, ids|
      get "/api/admin/orders", params: filter
      assert_equal ids, response.parsed_body["orders"].map { |o| o["id"] }, filter.inspect
    end

    # 販売者の期限切れは運営審査中（返金審査画面と同じ判定）
    travel 120.hours + 1.second
    login_admin(@plain)
    get "/api/admin/orders", params: { refund: "operator_reviewing" }
    assert_equal [ @order.id ], response.parsed_body["orders"].map { |o| o["id"] }
    assert_equal "operator_reviewing", response.parsed_body["orders"].first["refund"]["status"]
    assert_equal request.requested_at.iso8601, response.parsed_body["orders"].first["refund"]["requested_at"]
  end

  test "detail shows the purchase-time snapshot even after the program is deleted" do
    @program.update!(title: "変更後のタイトル")
    @program.update_columns(status: "draft")
    @program.destroy!

    login_admin(@plain)
    get "/api/admin/orders/#{@order.id}"
    program = response.parsed_body["order"]["program"]
    assert program["deleted"]
    assert_nil program["id"]
    assert_equal({ "title" => "脚の日", "category" => "power", "duration_value" => 4, "duration_unit" => "week",
                   "split_method" => "上下分割", "days_count" => 1, "exercises_count" => 1 },
                 program.slice("title", "category", "duration_value", "duration_unit", "split_method", "days_count", "exercises_count"))
    assert_equal @seller.id, response.parsed_body["order"]["seller"]["id"]
    assert_not_includes response.body, "スクワット", "no program body / training log content"

    # Demo orders granted before duration / split method were added to the snapshot: keys are omitted ("記録なし")
    @konbini.update_columns(snapshot: @konbini.snapshot.except("duration_value", "duration_unit", "split_method"))
    get "/api/admin/orders/#{@konbini.id}"
    assert_not response.parsed_body["order"]["program"].key?("duration_value")
    assert_not response.parsed_body["order"]["program"].key?("split_method")
  end

  test "viewing state follows the refund demo; refund link id only with refund view permission" do
    log = @buyer.training_logs.build(demo_program_access: @order, trained_on: Date.current)
    log.replace_exercises([ { key: "d1e1", sets: [ { weight: 1, reps: 1 } ] } ])
    log.note = "秘密のメモ"
    log.save!
    request = RefundRequest.submit_by_buyer!(access: @order, reason: "理由")

    login_admin(@plain)
    get "/api/admin/orders/#{@order.id}"
    body = response.parsed_body["order"]
    assert_equal "blocked_refund_review", body["viewing_state"]
    assert_equal "seller_reviewing", body["refund"]["status"]
    assert_nil body["refund"]["id"], "no link to the refund review without the refund view permission"
    assert_not body["can_view_refunds"]
    assert_not_includes response.body, "秘密のメモ"

    login_admin(@personal)
    get "/api/admin/orders/#{@order.id}"
    assert_equal request.id, response.parsed_body["order"]["refund"]["id"]

    judge = AdminUser.create!(email_address: "orders-judge@example.com", name: "判断", password: PASSWORD, refund_decision_access: true)
    travel 120.hours + 1.second
    request.decide!(admin: judge, decision: "rejected", reason: "却下")
    login_admin(@plain)
    get "/api/admin/orders/#{@order.id}"
    assert_equal "viewable", response.parsed_body["order"]["viewing_state"]
    assert_equal @order.reload.viewable?, true

    request2 = RefundRequest.create_exception!(access: @konbini, reason: "r", exception_reason: "e", admin: judge)
    travel 120.hours + 1.second
    request2.decide!(admin: judge, decision: "approved", reason: "承認")
    login_admin(@plain)
    get "/api/admin/orders/#{@konbini.id}"
    assert_equal "blocked_refunded", response.parsed_body["order"]["viewing_state"]
    assert_not @konbini.reload.viewable?

    @order.revoke!
    get "/api/admin/orders/#{@order.id}"
    assert_equal "revoked", response.parsed_body["order"]["viewing_state"]
  end

  test "outside development/test the list is empty (listable)" do
    login_admin(@plain)
    with_demo_disabled do
      get "/api/admin/orders"
      assert_response :ok
      assert_equal 0, response.parsed_body["total"]
      get "/api/admin/orders/#{@order.id}"
      assert_response :not_found
    end
  end

  test "there is no API to change or delete an order" do
    verbs = Rails.application.routes.routes
                 .select { |r| r.path.spec.to_s.start_with?("/api/admin/orders") }
                 .map(&:verb).uniq
    assert_equal [ "GET" ], verbs
    # export (4-1 CSV出力) は読み取りのみ
    assert_equal %w[export index show], Api::Admin::OrdersController.action_methods.to_a.sort
  end

  private
    def with_demo_disabled
      original = DemoProgramAccess.method(:enabled_environment?)
      DemoProgramAccess.define_singleton_method(:enabled_environment?) { false }
      yield
    ensure
      DemoProgramAccess.define_singleton_method(:enabled_environment?, original)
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
