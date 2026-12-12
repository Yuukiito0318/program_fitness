require "test_helper"

# 段階3：販売者の売上管理（3-1）と、運営の決済・売上・支払い（3-2）。すべてデモ（状態の記録だけ）。
# Weeks (assumption, config.x.payout): Monday–Sunday in Japan time, paid on the following Friday.
class SalesAndPayoutsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  MONDAY = Date.new(2026, 11, 30)
  WEDNESDAY = Time.zone.local(2026, 12, 2, 10, 0, 0)
  PAYMENT_DAY = Time.zone.local(2026, 12, 11, 0, 0, 0) # Friday after the week 11/30–12/6

  setup do
    travel_to WEDNESDAY
    @buyer = users(:one)
    @buyer.update!(nickname: "購入太郎")
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    @other_seller = User.create!(email_address: "seller2@example.com", password: "password", nickname: "別の販売者",
                                 birth_date: "1990-01-01", training_started_on: "2015-01-01")
    @order = order!(@seller, "脚の日", 999)
    @payer = AdminUser.create!(email_address: "payer@example.com", name: "支払い担当", password: PASSWORD, payout_management_access: true)
    @viewer = AdminUser.create!(email_address: "viewer@example.com", name: "閲覧のみ", password: PASSWORD, refund_decision_access: true)
  end

  # ---- 手数料（8%・1円未満切り捨て） ----
  test "the fee is 8% rounded down; the rest is the seller's share" do
    { 100 => [ 8, 92 ], 999 => [ 79, 920 ], 112 => [ 8, 104 ], 3000 => [ 240, 2760 ], 100_000 => [ 8000, 92_000 ] }.each do |price, (fee, share)|
      order = DemoProgramAccess.new(price: price)
      assert_equal [ fee, share ], [ order.platform_fee, order.seller_share ], "price #{price}"
    end
  end

  # ---- 状態：保留・返金完了 ----
  test "an order is unpaid, held while under refund review, 0 after the refund, unpaid again when rejected" do
    assert_status "unpaid", 920
    request = RefundRequest.submit_by_buyer!(access: @order, reason: "理由")
    assert_status "held", 920
    travel 1.hour
    request.respond_by_seller!(opinion: "意見")
    assert_status "held", 920
    request.decide!(admin: @viewer, decision: "rejected", reason: "理由")
    assert_status "unpaid", 920

    refunded = order!(@seller, "腕の日", 3000)
    request = RefundRequest.submit_by_buyer!(access: refunded, reason: "理由")
    request.respond_by_seller!(opinion: "意見")
    request.decide!(admin: @viewer, decision: "approved", reason: "理由")
    @order = refunded.reload
    assert_status "refunded", 0
    assert_equal 0, @order.platform_fee
  end

  # ---- 週の区切り ----
  test "weeks are Monday to Sunday in Japan time and are paid from the following Friday" do
    assert_equal MONDAY, PayoutSchedule.week_start(Time.zone.local(2026, 11, 30, 0, 0, 0))
    assert_equal MONDAY, PayoutSchedule.week_start(Time.zone.local(2026, 12, 6, 23, 59, 59))
    assert_equal MONDAY, PayoutSchedule.week_start(Time.utc(2026, 11, 29, 15, 0, 0)), "Sunday in UTC is already Monday in Japan"
    assert_equal MONDAY + 7, PayoutSchedule.week_start(Time.zone.local(2026, 12, 7, 0, 0, 0))
    assert_equal Date.new(2026, 12, 11), PayoutSchedule.payment_date(MONDAY)
    travel_to PAYMENT_DAY - 1.second
    assert_not PayoutSchedule.due?(MONDAY)
    travel_to PAYMENT_DAY
    assert PayoutSchedule.due?(MONDAY)
    assert_equal Date.new(2026, 12, 11), PayoutSchedule.next_payment_date, "the payment day itself counts"
    travel 1.day
    assert_equal Date.new(2026, 12, 18), PayoutSchedule.next_payment_date
    assert_equal "月曜日から日曜日までの購入分を、締めの5日後（金曜日）以降に支払い", PayoutSchedule.description
  end

  test "the week follows the single setting" do
    settings = Rails.application.config.x.payout
    settings.week_starts_on = :sunday
    assert_equal Date.new(2026, 11, 29), PayoutSchedule.week_start(WEDNESDAY)
  ensure
    settings.week_starts_on = :monday
  end

  # ---- 3-1 販売者 ----
  test "a seller sees only their own sales, without any buyer information" do
    get "/api/my/sales"
    assert_response :unauthorized

    order!(@seller, "腕の日", 3000)
    foreign = order!(@other_seller, "他人の商品", 5000)
    RefundRequest.submit_by_buyer!(access: @order, reason: "秘密の理由")
    login_user(@seller)
    get "/api/my/sales"
    assert_response :ok
    body = response.parsed_body
    assert_equal({ "seller_share_total" => 3680, "held" => 920, "next_payment_date" => "2026-12-04",
                   "next_payment_amount" => 0, "later_amount" => 2760 }, body["summary"])
    assert_equal [ [ "腕の日", 1, 2760 ], [ "脚の日", 1, 920 ] ],
                 body["products"].map { |p| p.values_at("title", "sold_count", "seller_share") }
    assert_equal [ { "week_start" => "2026-11-30", "week_end" => "2026-12-06", "payment_date" => "2026-12-11",
                     "orders_count" => 1, "amount" => 2760 } ], body["upcoming"]
    assert_empty body["payouts"]
    text = response.body

    get "/api/my/sales/orders"
    assert_response :ok
    assert_equal 2, response.parsed_body["total"]
    assert_equal %w[order_number paid_at payout_status payout_status_label platform_fee price program_title purchased_at seller_share],
                 response.parsed_body["orders"].first.keys.sort
    (text + response.body).then do |all|
      [ "購入太郎", @buyer.email_address, "秘密の理由", "他人の商品", foreign.order_number ].each { |s| assert_not_includes all, s }
    end

    travel_to PAYMENT_DAY - 1.day
    login_user(@seller)
    get "/api/my/sales"
    assert_equal({ "next_payment_date" => "2026-12-11", "next_payment_amount" => 2760, "later_amount" => 0 },
                 response.parsed_body["summary"].slice("next_payment_date", "next_payment_amount", "later_amount"))
  end

  # ---- 3-2 運営：一覧 ----
  test "operators see every order with fee, share and payment state, and can filter; users cannot" do
    login_user(@seller)
    get "/api/admin/sales"
    assert_response :unauthorized
    get "/api/admin/payouts"
    assert_response :unauthorized

    held = order!(@other_seller, "腕の日", 3000)
    RefundRequest.submit_by_buyer!(access: held, reason: "理由")
    login_admin(@viewer)
    get "/api/admin/sales"
    assert_response :ok
    body = response.parsed_body
    assert_equal 2, body["total"]
    assert_equal({ "price" => 3999, "platform_fee" => 319, "seller_share" => 3680 }, body["totals"])
    row = body["orders"].find { |o| o["id"] == @order.id }
    assert_equal [ 999, 79, 920, "unpaid", "未払い" ], row.values_at("price", "platform_fee", "seller_share", "payout_status", "payout_status_label")
    assert_not_includes response.body, "example.com", "no email address without the personal information permission"

    { "unpaid" => [ @order.id ], "held" => [ held.id ], "paid" => [], "refunded" => [] }.each do |status, ids|
      get "/api/admin/sales", params: { payout_status: status }
      assert_equal ids, response.parsed_body["orders"].map { |o| o["id"] }, status
    end
    get "/api/admin/sales", params: { seller: "販売花" }
    assert_equal [ @order.id ], response.parsed_body["orders"].map { |o| o["id"] }
    get "/api/admin/sales", params: { seller: "##{@other_seller.id}" }
    assert_equal [ held.id ], response.parsed_body["orders"].map { |o| o["id"] }
  end

  test "weekly targets: totals per seller and week, without held, refunded and paid orders" do
    order!(@seller, "腕の日", 3000)
    order!(@other_seller, "背中の日", 500)
    held = order!(@seller, "胸の日", 10_000)
    RefundRequest.submit_by_buyer!(access: held, reason: "理由")
    travel_to WEDNESDAY + 7.days
    order!(@seller, "次の週", 1000)
    travel_to PAYMENT_DAY

    login_admin(@viewer)
    get "/api/admin/payouts"
    assert_response :ok
    body = response.parsed_body
    assert_equal false, body["can_record"]
    assert_equal [ [ @seller.id, "2026-11-30", 2, 3680, true ], [ @other_seller.id, "2026-11-30", 1, 460, true ],
                   [ @seller.id, "2026-12-07", 1, 920, false ] ],
                 body["targets"].map { |t| [ t["seller"]["id"], t["week_start"], t["order_ids"].size, t["amount"], t["due"] ] }
  end

  # ---- 3-2 運営：支払済みの記録 ----
  test "recording a payment: audit log, notification, the seller's payment history; a second recording is refused" do
    travel_to PAYMENT_DAY
    login_admin(@payer)
    record
    assert_response :created
    payout = Payout.sole
    assert_equal [ @seller, @payer, MONDAY, MONDAY + 6, 920, 1 ],
                 [ payout.seller, payout.recorded_by, payout.week_start, payout.week_end, payout.amount, payout.orders_count ]
    assert_equal [ 999, 79, 920 ], payout.items.sole.then { |i| [ i.price, i.platform_fee, i.seller_amount ] }

    log = AdminAuditLog.where(action: "record_payout").sole
    assert_equal [ @payer, payout, 920 ], [ log.admin_user, log.target, log.metadata["amount"] ]
    notification = @seller.notifications.where(kind: "payout_recorded").sole
    assert_equal "支払いが完了しました（デモ）", notification.title
    assert_match "920円", notification.body
    assert_match "実際の支払いは行われません", notification.body
    assert_equal "/sales", notification.link_path

    record # again
    assert_response :conflict
    assert_match "すでに支払済み", response.parsed_body["error"]
    assert_equal [ 1, 1 ], [ Payout.count, @seller.notifications.where(kind: "payout_recorded").count ]
    assert_raises(ActiveRecord::RecordNotUnique) do # the database refuses as well
      Payout.transaction(requires_new: true) do
        PayoutItem.create!(payout: payout, demo_program_access: @order, price: 1, platform_fee: 0, seller_amount: 1)
      end
    end

    get "/api/admin/payouts"
    assert_empty response.parsed_body["targets"]
    assert_equal [ "支払い担当" ], response.parsed_body["payouts"].map { |p| p["recorded_by"] }
    login_user(@seller)
    get "/api/my/sales"
    assert_equal [ [ "2026-11-30", "2026-12-06", 1, 920 ] ],
                 response.parsed_body["payouts"].map { |p| p.values_at("week_start", "week_end", "orders_count", "amount") }
    assert_equal 0, response.parsed_body["summary"]["next_payment_amount"]
  end

  test "recording is refused: no permission, before the payment day, held orders, changed orders, wrong week / seller" do
    travel_to PAYMENT_DAY
    login_admin(@viewer)
    record
    assert_response :forbidden

    login_admin(@payer)
    record(week_start: "2026-12-01")
    assert_response :conflict
    record(week_start: "x")
    assert_response :unprocessable_content
    record(seller: @buyer)
    assert_response :conflict
    record(order_ids: [ @order.id, 0 ])
    assert_response :conflict
    assert_match "変わりました", response.parsed_body["error"]

    travel_to PAYMENT_DAY - 1.second
    login_admin(@payer)
    record
    assert_response :conflict
    assert_match "支払日", response.parsed_body["error"]

    travel_to WEDNESDAY + 1.hour
    RefundRequest.submit_by_buyer!(access: @order, reason: "理由")
    travel_to PAYMENT_DAY
    login_admin(@payer)
    record
    assert_response :conflict
    assert_equal [ 0, 0, 0 ], [ Payout.count, AdminAuditLog.where(action: "record_payout").count, Notification.where(kind: "payout_recorded").count ]
  end

  test "an order released from a hold after its week was recorded can be recorded later" do
    late = order!(@seller, "胸の日", 3000)
    request = RefundRequest.submit_by_buyer!(access: late, reason: "理由")
    travel_to PAYMENT_DAY
    login_admin(@payer)
    record
    assert_response :created
    request.decide!(admin: @viewer, decision: "rejected", reason: "理由")
    record(order_ids: [ late.id ])
    assert_response :created
    assert_equal [ 920, 2760 ], Payout.order(:id).pluck(:amount)
  end

  test "a withdrawn seller gets no notification, and a refund after the payment keeps the record" do
    travel_to PAYMENT_DAY
    @seller.update_columns(withdrawn_at: Time.current)
    login_admin(@payer)
    record
    assert_response :created
    assert_equal 0, @seller.notifications.count
    RefundRequest.create_exception!(access: @order, reason: "理由", exception_reason: "例外", admin: @viewer)
    RefundRequest.sole.update!(status: "refunded")
    get "/api/admin/sales"
    row = response.parsed_body["orders"].sole
    assert_equal [ "paid", 0, true ], row.values_at("payout_status", "seller_share", "refunded_after_payment")
    assert_equal 920, Payout.sole.amount
  end

  test "outside development / test there is nothing to pay" do
    travel_to PAYMENT_DAY
    login_admin(@payer)
    original = DemoProgramAccess.method(:enabled_environment?)
    DemoProgramAccess.define_singleton_method(:enabled_environment?) { false }
    get "/api/admin/payouts"
    assert_empty response.parsed_body["targets"]
    record
    assert_response :conflict
  ensure
    DemoProgramAccess.define_singleton_method(:enabled_environment?, original) if original
  end

  private
    def order!(seller, title, price)
      program = seller.programs.create!(title: title, price: price, status: :published, published_at: Time.current)
      DemoProgramAccess.grant!(user: @buyer, program: program)
    end

    def assert_status(status, share)
      order = DemoProgramAccess.find(@order.id)
      assert_equal [ status, share ], [ order.payout_status, order.seller_share ]
      DemoProgramAccess::PAYOUT_STATUS_LABELS.each_key do |s|
        assert_equal s == status, DemoProgramAccess.public_send(:"payout_#{s}").exists?(order.id), "scope payout_#{s} for a #{status} order"
      end
    end

    def record(seller: @seller, week_start: "2026-11-30", order_ids: [ @order.id ])
      post "/api/admin/payouts", params: { seller_id: seller.id, week_start: week_start, order_ids: order_ids }, headers: HEADERS, as: :json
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
