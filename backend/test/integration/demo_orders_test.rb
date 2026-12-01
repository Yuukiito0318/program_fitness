require "test_helper"

# Demo order created when the checkout DEMO completes (POST /api/my/demo_orders). No payment.
class DemoOrdersTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  START = Time.zone.local(2026, 12, 1, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one) # born 1990, training since 2015
    @buyer.update!(email_verified_at: 1.day.ago, nickname: "購入者")
    @seller = users(:two)
    @program = @seller.programs.create!(
      title: "脚の日", status: :published, published_at: Time.current, price: 3000, category: "power",
      duration_value: 4, duration_unit: "week", split_method: "上下分割",
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5) ]) ]
    )
    @cheap = @seller.programs.create!(title: "安いプログラム", status: :published, published_at: Time.current, price: 999)
  end

  test "an eligible verified user creates card and konbini demo orders with server-side price, time, seller and snapshot" do
    login_user(@buyer)
    assert_difference -> { DemoProgramAccess.count }, 1 do
      post_order(@program.id, "card")
    end
    assert_response :created
    order = response.parsed_body["order"]
    access = DemoProgramAccess.find(order["purchase_id"])
    assert_equal @buyer, access.user
    assert_equal @seller, access.seller
    assert_equal 3000, access.price
    assert_equal "card", access.payment_method
    assert_equal START, access.purchased_at
    assert_match(/\ADEMO-20261201-/, order["order_number"])
    assert_equal access.order_number, order["order_number"]
    assert_equal "脚の日", access.snapshot["title"]
    assert_equal "スクワット", access.snapshot["days"].first["exercises"].first["name"]

    exact = @seller.programs.create!(title: "ちょうど千円", status: :published, published_at: Time.current, price: 1000)
    post_order(exact.id, "konbini")
    assert_response :created
    assert_equal "konbini", DemoProgramAccess.find(response.parsed_body["order"]["purchase_id"]).payment_method
  end

  test "extra parameters such as card details are neither saved nor used" do
    login_user(@buyer)
    post "/api/my/demo_orders", headers: HEADERS, as: :json, params: {
      demo_order: { program_id: @program.id, payment_method: "card", price: 1, card_number: "4242424242424242",
                    cvc: "123", expiry: "12/30", account_number: "1234567", purchased_at: "2020-01-01T00:00:00Z" },
      card_number: "4242424242424242"
    }
    assert_response :created
    access = DemoProgramAccess.find(response.parsed_body["order"]["purchase_id"])
    assert_equal 3000, access.price, "price comes from the program"
    assert_equal START, access.purchased_at, "time comes from the server"
    stored = access.attributes.to_json
    assert_not_includes stored, "4242424242424242"
    assert_not_includes stored, "1234567"
    assert_not_includes response.body, "4242424242424242"
    assert_not DemoProgramAccess.column_names.intersect?(%w[card_number cvc expiry account_number])
  end

  test "not logged in is 401" do
    post_order(@program.id, "card")
    assert_response :unauthorized
    assert_equal 0, DemoProgramAccess.count
  end

  test "refusals: unverified email, requirements, unpublished / missing program, own program, method, cheap konbini, already purchased" do
    login_user(@buyer)

    @buyer.update!(email_verified_at: nil)
    assert_refused(@program.id, "card", :forbidden, "email_not_verified")
    @buyer.update!(email_verified_at: 1.day.ago)

    young = User.create!(email_address: "young@example.com", password: "password", birth_date: 17.years.ago.to_date,
                         training_started_on: 5.years.ago.to_date, email_verified_at: Time.current)
    novice = User.create!(email_address: "novice@example.com", password: "password", birth_date: "1990-01-01",
                          training_started_on: 2.years.ago.to_date, email_verified_at: Time.current)
    [ young, novice ].each do |u|
      login_user(u)
      assert_refused(@program.id, "card", :forbidden, "purchase_requirements_not_met")
    end

    login_user(@buyer)
    draft = @seller.programs.create!(title: "下書き", price: 3000)
    assert_refused(draft.id, "card", :not_found, "program_not_found")
    assert_refused(0, "card", :not_found, "program_not_found")

    own = @buyer.programs.create!(title: "自分の", status: :published, published_at: Time.current, price: 3000)
    assert_refused(own.id, "card", :forbidden, "own_program")

    assert_no_difference -> { DemoProgramAccess.count } do
      post_order(@program.id, "bank_transfer")
    end
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("payment_method")

    assert_refused(@cheap.id, "konbini", :unprocessable_content, "konbini_unavailable")
    post_order(@cheap.id, "card")
    assert_response :created, "card works at any price"

    post_order(@program.id, "card")
    assert_response :created
    first_id = response.parsed_body["order"]["purchase_id"]
    assert_refused(@program.id, "konbini", :conflict, "already_purchased")
    assert_equal first_id, response.parsed_body["purchase_id"]
  end

  test "outside development / test the endpoint is 404 and nothing is created" do
    login_user(@buyer)
    with_demo_disabled do
      post_order(@program.id, "card")
      assert_response :not_found
    end
    logout
    with_demo_disabled do
      post_order(@program.id, "card")
      assert_response :not_found, "404 even without login"
    end
    assert_equal 0, DemoProgramAccess.count
  end

  test "a created demo order appears in purchase history, refund requests, and the admin order history" do
    login_user(@buyer)
    post_order(@program.id, "card")
    id = response.parsed_body["order"]["purchase_id"]

    get "/api/my/purchases"
    assert_equal [ id ], response.parsed_body["purchases"].map { |p| p["id"] }
    get "/api/my/purchases/#{id}"
    assert response.parsed_body["purchase"]["viewable"]
    get "/api/my/training_programs"
    assert_equal [ id ], response.parsed_body["programs"].map { |p| p["access_id"] }

    post "/api/my/purchases/#{id}/refund_request", params: { reason: "合わなかった" }, headers: HEADERS, as: :json
    assert_response :created

    login_user(@seller)
    get "/api/my/sales_refund_requests"
    assert_equal 1, response.parsed_body["refund_requests"].size

    admin = AdminUser.create!(email_address: "demo-orders-admin@example.com", name: "運営", password: "admin-password-123")
    post "/api/admin/session", params: { email_address: admin.email_address, password: "admin-password-123" }, headers: HEADERS, as: :json
    get "/api/admin/orders"
    row = response.parsed_body["orders"].first
    assert_equal id, row["id"]
    assert_equal "seller_reviewing", row["refund"]["status"]
  end

  test "the konbini minimum price is the same on the server and in the demo screen" do
    source = Rails.root.join("../frontend/src/demo/checkout/demoValidation.ts").read
    frontend_value = source[/export const DEMO_KONBINI_MIN_PRICE = ([\d_]+)/, 1]
    assert frontend_value, "DEMO_KONBINI_MIN_PRICE not found in demoValidation.ts"
    assert_equal DemoProgramAccess::KONBINI_MIN_PRICE, frontend_value.delete("_").to_i
  end

  private
    def post_order(program_id, method)
      post "/api/my/demo_orders", params: { demo_order: { program_id: program_id, payment_method: method } }, headers: HEADERS, as: :json
    end

    def assert_refused(program_id, method, status, code)
      assert_no_difference -> { DemoProgramAccess.count } do
        post_order(program_id, method)
      end
      assert_response status
      assert_equal code, response.parsed_body["code"]
      assert response.parsed_body["error"].present?
    end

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

    def logout
      delete "/api/session", headers: HEADERS
    end
end
