require "test_helper"

# 4-2 ダッシュボードの集計：日別・月別（日本時間の区切り）、取引（販売数・売上・運営手数料・支払いの状態）、
# 決済（支払い方法別・返金申請中・返金済み）。
class AdminDashboardStatsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    travel_to Time.zone.local(2026, 12, 10, 12, 0, 0)
    @admin = AdminUser.create!(email_address: "dash@example.com", name: "集計", password: PASSWORD, refund_decision_access: true)
    User.update_all(created_at: Time.zone.local(2026, 10, 1, 9, 0, 0)) # fixtures: registered before the periods below
    @seller = users(:two)
    @buyer = users(:one)
  end

  test "users are counted per day in Japan time: 23:59 JST is still the same day" do
    user_at(Time.zone.local(2026, 12, 1, 23, 59, 0))
    user_at(Time.zone.local(2026, 12, 2, 0, 0, 0))
    user_at(Time.utc(2026, 12, 1, 15, 30, 0)) # = 12/2 00:30 JST
    suspend(users(:one), Time.zone.local(2026, 12, 2, 10, 0, 0))

    data = dashboard(unit: "day", from: "2026-12-01", to: "2026-12-03")
    rows = data["user_stats"]["rows"].index_by { |r| r["period"] }
    assert_equal %w[2026-12-01 2026-12-02 2026-12-03], rows.keys
    assert_equal [ 1, 2, 0 ], rows.values.map { |r| r["new_users"] }
    fixtures = 2
    assert_equal [ fixtures + 1, fixtures + 3, fixtures + 3 ], rows.values.map { |r| r["total_users"] }, "registered by the end of each day"
    assert_equal [ 0, 1, 0 ], rows.values.map { |r| r["suspensions"] }
    assert_equal({ "new_users" => 3, "suspensions" => 1, "total_users" => fixtures + 3 }, data["user_stats"]["totals"])
  end

  test "users are counted per month; the month starts at 00:00 JST on the 1st" do
    user_at(Time.zone.local(2026, 11, 30, 23, 59, 0))
    user_at(Time.utc(2026, 11, 30, 15, 0, 0)) # = 12/1 00:00 JST
    data = dashboard(unit: "month", from: "2026-11", to: "2026-12")
    assert_equal [ [ "2026-11", 1 ], [ "2026-12", 1 ] ], data["user_stats"]["rows"].map { |r| [ r["period"], r["new_users"] ] }
  end

  test "transactions: orders, sales and the 8% fee without refunded orders, and the payment states" do
    a = order(3000, "card", Time.zone.local(2026, 12, 8, 10, 0, 0))
    b = order(999, "konbini", Time.zone.local(2026, 12, 8, 23, 59, 0))
    c = order(500, "card", Time.zone.local(2026, 12, 9, 10, 0, 0))
    refund!(b, approve: true)                 # refunded: 0 yen, still one order
    RefundRequest.submit_by_buyer!(access: c, reason: "理由") # under review: held
    _ = a

    data = dashboard(unit: "day", from: "2026-12-08", to: "2026-12-09")
    rows = data["transactions"]["rows"].index_by { |r| r["period"] }
    assert_equal 2, rows["2026-12-08"]["orders"]
    assert_equal 3000, rows["2026-12-08"]["sales"]
    assert_equal 240, rows["2026-12-08"]["platform_fee"]
    assert_equal 1, rows["2026-12-08"]["refunded_orders"]
    assert_equal({ "unpaid" => 1, "held" => 0, "refunded" => 1, "paid" => 0 }, rows["2026-12-08"]["payout"])
    assert_equal({ "unpaid" => 0, "held" => 1, "refunded" => 0, "paid" => 0 }, rows["2026-12-09"]["payout"])
    totals = data["transactions"]["totals"]
    assert_equal [ 3, 3500, 280 ], totals.values_at("orders", "sales", "platform_fee")

    payments = data["payments"]
    assert_equal({ "card" => 2, "konbini" => 1 }, payments["by_method"].to_h { |m| [ m["payment_method"], m["count"] ] })
    assert_equal [ 3, 1, 1 ], payments.values_at("completed", "refund_under_review", "refunded")
  end

  test "default periods, swapped dates and the limit (assumption: 92 days / 24 months)" do
    data = dashboard
    assert_equal [ "day", "2026-11-27", "2026-12-10" ], data["period"].values_at("unit", "from", "to")
    assert_equal 14, data["user_stats"]["rows"].size

    data = dashboard(unit: "day", from: "2026-12-05", to: "2026-12-01")
    assert_equal [ "2026-12-01", "2026-12-05" ], data["period"].values_at("from", "to")

    data = dashboard(unit: "day", from: "2025-01-01", to: "2026-12-10")
    assert_equal 92, data["user_stats"]["rows"].size
    assert_match "最大92日", data["period"]["notice"]

    data = dashboard(unit: "month")
    assert_equal [ "2026-07", "2026-12" ], data["period"].values_at("from", "to")
  end

  test "the waiting counts are unchanged" do
    data = dashboard
    assert data.key?("reports")
    assert data.key?("refunds")
    assert_not data.key?("inquiries"), "only with the inquiry permission"
  end

  private
    def dashboard(**query)
      admin_login
      get "/api/admin/dashboard", params: query, headers: HEADERS
      assert_response :success
      response.parsed_body
    end

    def admin_login
      return if @logged_in

      post "/api/admin/session", params: { email_address: @admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
      @logged_in = true
    end

    def user_at(time)
      @n = (@n || 0) + 1
      User.create!(email_address: "u#{@n}@example.com", password: "password", nickname: "利用者#{@n}", birth_date: "1990-01-01",
                   training_started_on: "2015-01-01", created_at: time)
    end

    def suspend(user, time)
      AccountSuspension.create!(user: user, user_reason: "理由", starts_at: time, suspended_by: @admin)
    end

    def order(price, method, time)
      @p = (@p || 0) + 1
      program = @seller.programs.create!(title: "P#{@p}", price: price, status: :published, published_at: time)
      DemoProgramAccess.grant!(user: @buyer, program: program, purchased_at: time, payment_method: method)
    end

    def refund!(order, approve:)
      travel_to(order.purchased_at + 1.hour) do
        request = RefundRequest.submit_by_buyer!(access: order, reason: "理由")
        request.respond_by_seller!(opinion: "意見")
        request.decide!(admin: @admin, decision: approve ? "approved" : "rejected", reason: "理由")
      end
    end
end
