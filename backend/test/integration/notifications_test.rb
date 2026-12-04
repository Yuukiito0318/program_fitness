require "test_helper"

# 通知一覧と運営からのお知らせ配信（2026-12-04 の決定 N1-N9）.
class NotificationsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  ADMIN_PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 4, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one)
    @buyer.update!(nickname: "購入者N", email_verified_at: Time.current)
    @seller = make_user("seller-n@example.com", "販売者N")
    @third = make_user("third-n@example.com", "第三者N")
    @program = @seller.programs.create!(
      title: "脚の日", status: :published, published_at: Time.current, price: 3000,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5) ]) ]
    )
    @admin = AdminUser.create!(email_address: "n-admin@example.com", name: "運営N", password: ADMIN_PASSWORD,
                               refund_view_access: true, refund_decision_access: true, inquiry_management_access: true)
    @plain_admin = AdminUser.create!(email_address: "n-plain@example.com", name: "権限なし", password: ADMIN_PASSWORD)
  end

  # ---- N1: events ----
  test "N1: a purchase notifies the buyer and the seller, nobody else" do
    login(@buyer)
    post "/api/my/demo_orders", params: { demo_order: { program_id: @program.id, payment_method: "card" } }, headers: HEADERS, as: :json
    assert_response :created
    access = @buyer.demo_program_accesses.last
    assert_equal [ [ "purchase_completed", "/purchases/#{access.id}" ] ], @buyer.notifications.pluck(:kind, :link_path)
    assert_equal [ [ "program_purchased", "/my/programs/#{@program.id}" ] ], @seller.notifications.pluck(:kind, :link_path)
    assert_equal 0, @third.notifications.count
    assert_match access.order_number, @buyer.notifications.last.body
  end

  test "N1: refund request, seller response and the decision notify the buyer and the seller" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    login(@buyer)
    post "/api/my/purchases/#{access.id}/refund_request", params: { reason: "内容が違う" }, headers: HEADERS, as: :json
    assert_response :created
    request = access.reload.refund_request
    assert_equal %w[refund_requested], @buyer.notifications.pluck(:kind)
    received = @seller.notifications.sole
    assert_equal [ "refund_received", "/sales/refunds/#{request.id}" ], [ received.kind, received.link_path ]
    assert_match "対応期限：2026年12月9日 10:00", received.body

    request.respond_by_seller!(opinion: "説明済み")
    login_admin(@admin)
    post "/api/admin/refund_requests/#{request.id}/decision", params: { decision: "rejected", decision_reason: "内部の判断理由" },
                                                              headers: HEADERS, as: :json
    assert_response :ok
    assert_equal %w[refund_requested refund_rejected], @buyer.notifications.order(:id).pluck(:kind)
    assert_equal %w[refund_received sales_refund_rejected], @seller.notifications.order(:id).pluck(:kind)
    assert_equal 0, @third.notifications.count
  end

  test "N1: an approved refund and a 72-hour exception use their own kinds" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 4.days.ago)
    login_admin(@admin)
    post "/api/admin/refund_requests", params: { order_number: access.order_number, reason: "特別な事情", exception_reason: "例外の理由" },
                                       headers: HEADERS, as: :json
    assert_response :created
    assert_equal %w[refund_exception_registered], @buyer.notifications.pluck(:kind)
    request = access.reload.refund_request
    travel 6.days # the seller deadline passed: direct review
    login_admin(@admin) # the operator session expired meanwhile
    post "/api/admin/refund_requests/#{request.id}/decision", params: { decision: "approved", decision_reason: "認める" },
                                                              headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "refund_approved", @buyer.notifications.order(:id).last.kind
    assert_equal "sales_refund_approved", @seller.notifications.order(:id).last.kind
  end

  test "N1: inquiry replies and expected reply dates notify the user who asked (logged-in inquiries)" do
    inquiry = Inquiry.submit!(user: @buyer, category: "purchase", subject: "返金について", body: "本文")
    login_admin(@admin)
    post "/api/admin/inquiries/#{inquiry.id}/replies", params: { body: "回答します" }, headers: HEADERS, as: :json
    assert_response :created
    patch "/api/admin/inquiries/#{inquiry.id}", params: { expected_reply_on: "2026-12-10" }, headers: HEADERS, as: :json
    assert_response :ok
    kinds = @buyer.notifications.order(:id).map { |n| [ n.kind, n.link_path, n.body ] }
    assert_equal [ "inquiry_replied", "/inquiries/#{inquiry.id}", "お問い合わせ「返金について」（No.#{inquiry.id}）に返信がありました。" ], kinds[0]
    assert_equal [ "inquiry_expected_reply_date", "/inquiries/#{inquiry.id}",
                   "お問い合わせ「返金について」（No.#{inquiry.id}）の回答予定日：2026年12月10日" ], kinds[1]
    assert_equal 0, @seller.notifications.count
  end

  test "N1: operator actions notify the seller, the review author and the reporter" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    review = Review.create!(demo_program_access: access, program: @program, user: @buyer, rating: 1, body: "ひどい")
    report = Report.create!(reporter: @third, reported_user: @buyer, target_kind: "review", target_key: "review:#{review.id}",
                            review: review, reason_category: "harassment", detail: "暴言です",
                            snapshot: { "rating" => 1, "body" => "ひどい", "author_nickname" => "購入者N", "program_title" => "脚の日" })
    login_admin(@admin)
    post "/api/admin/programs/#{@program.id}/suspension", params: { reason: "購入者には見せない理由" }, headers: HEADERS, as: :json
    assert_response :created
    delete "/api/admin/programs/#{@program.id}/suspension", params: { reason: "確認済み" }, headers: HEADERS, as: :json
    assert_response :ok
    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: "規約違反（運営の理由）" }, headers: HEADERS, as: :json
    assert_response :ok
    patch "/api/admin/reports/#{report.id}", params: { status: "in_progress" }, headers: HEADERS, as: :json
    assert_equal 0, @third.notifications.count, "not yet: only when handling is over"
    patch "/api/admin/reports/#{report.id}", params: { status: "resolved", note: "運営のメモ：レビューを削除" }, headers: HEADERS, as: :json
    assert_response :ok

    assert_equal %w[program_admin_suspended program_admin_unsuspended], @seller.notifications.order(:id).pluck(:kind)
    assert_equal [ [ "review_removed", "/purchases/#{access.id}" ] ], @buyer.notifications.pluck(:kind, :link_path)
    closed = @third.notifications.sole
    assert_equal [ "report_closed", "/reports" ], [ closed.kind, closed.link_path ]
    assert_equal "「脚の日」へのレビューへの通報について、運営の対応が終わりました。", closed.body
  end

  # ---- N2: what notifications never contain ----
  test "N2: notifications never show other people's emails, operator notes, reasons, report outcomes or reporters" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    review = Review.create!(demo_program_access: access, program: @program, user: @buyer, rating: 1, body: "ひどい")
    report = Report.create!(reporter: @third, reported_user: @buyer, target_kind: "review", target_key: "review:#{review.id}",
                            review: review, reason_category: "harassment", detail: "暴言です",
                            snapshot: { "program_title" => "脚の日", "author_nickname" => "購入者N" })
    Notifier.purchase_completed(access)
    login_admin(@admin)
    post "/api/admin/programs/#{@program.id}/suspension", params: { reason: "非公開の停止理由" }, headers: HEADERS, as: :json
    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: "運営の削除理由" }, headers: HEADERS, as: :json
    patch "/api/admin/reports/#{report.id}", params: { status: "in_progress" }, headers: HEADERS, as: :json
    patch "/api/admin/reports/#{report.id}", params: { status: "resolved", note: "運営メモ：削除済み" }, headers: HEADERS, as: :json

    [ @buyer, @seller, @third ].each do |user|
      delete "/api/session", headers: HEADERS
      login(user)
      get "/api/my/notifications"
      assert_response :ok
      [ @buyer.email_address, @seller.email_address, @third.email_address, "非公開の停止理由", "運営の削除理由", "運営メモ",
        "削除済み", "第三者N", "購入者N" ].each do |secret|
        assert_not_includes response.body, secret, "#{user.nickname}'s notifications must not contain #{secret}"
      end
    end
  end

  # ---- N3: unread / read ----
  test "N3: unread count, reading one, reading all; another user's notification cannot be read" do
    first = Notifier.send(:notify, @buyer, "program_purchased", { title: "A" }, "/my/programs")
    Notifier.send(:notify, @buyer, "program_purchased", { title: "B" }, "/my/programs")
    others = Notifier.send(:notify, @third, "program_purchased", { title: "C" }, "/my/programs")
    published = publish_announcement!("お知らせ1")
    login(@buyer)

    get "/api/my/notifications/unread_count"
    assert_equal 3, response.parsed_body["unread_count"], "2 notifications + 1 announcement"
    post "/api/my/notifications/#{first.id}/read", headers: HEADERS
    assert_response :ok
    assert_equal 2, response.parsed_body["unread_count"]
    post "/api/my/notifications/#{others.id}/read", headers: HEADERS
    assert_response :not_found
    assert_nil others.reload.read_at

    get "/api/my/announcements/#{published.id}"
    assert_response :ok
    assert_equal 1, response.parsed_body["unread_count"], "opening an announcement reads it"
    post "/api/my/notifications/read_all", headers: HEADERS
    assert_equal 0, response.parsed_body["unread_count"]
    get "/api/my/notifications"
    assert(response.parsed_body["items"].all? { |i| i["read"] })
    delete "/api/session", headers: HEADERS
    login(@third)
    get "/api/my/notifications/unread_count"
    assert_equal 2, response.parsed_body["unread_count"], "the other user's state is untouched"
  end

  # ---- N4: delete / hide ----
  test "N4: a user deletes their own notification and hides an announcement; other users are not affected" do
    mine = Notifier.send(:notify, @buyer, "program_purchased", { title: "A" }, "/my/programs")
    others = Notifier.send(:notify, @third, "program_purchased", { title: "C" }, "/my/programs")
    announcement = publish_announcement!("全員へ")
    login(@buyer)
    delete "/api/my/notifications/#{others.id}", headers: HEADERS
    assert_response :not_found
    delete "/api/my/notifications/#{mine.id}", headers: HEADERS
    assert_response :ok
    delete "/api/my/announcements/#{announcement.id}", headers: HEADERS
    assert_response :ok
    get "/api/my/notifications"
    assert_empty response.parsed_body["items"]
    assert_equal 0, response.parsed_body["unread_count"]
    get "/api/my/announcements/#{announcement.id}"
    assert_response :not_found

    delete "/api/session", headers: HEADERS
    login(@third)
    get "/api/my/notifications"
    assert_equal [ "announcement-#{announcement.id}", "notification-#{others.id}" ], response.parsed_body["items"].map { |i| i["key"] }
  end

  test "the list mixes notifications and announcements newest first, 20 per page" do
    21.times { |i| travel(1.minute) { Notifier.send(:notify, @buyer, "program_purchased", { title: "P#{i}" }, "/my/programs") } }
    travel 30.minutes
    announcement = publish_announcement!("最新のお知らせ", body: "長い本文" * 40)
    login(@buyer)
    get "/api/my/notifications"
    body = response.parsed_body
    assert_equal [ 22, 2, 20 ], [ body["total"], body["total_pages"], body["items"].size ]
    first = body["items"].first
    assert_equal [ "announcement", announcement.id, "運営からのお知らせ" ], first.values_at("type", "id", "category_label")
    assert first["body"].end_with?("…"), "long bodies are cut in the list"
    get "/api/my/notifications", params: { page: 2 }
    assert_equal 2, response.parsed_body["items"].size
  end

  # ---- N5-N8: announcements ----
  test "N5-N8: drafts are hidden, publishing shows it to everyone (also later users), editing keeps read state" do
    login_admin(@plain_admin) # N6: any enabled operator
    post "/api/admin/announcements", params: { title: "メンテナンスのお知らせ", body: "12月10日に行います" }, headers: HEADERS, as: :json
    assert_response :created
    id = response.parsed_body["announcement"]["id"]
    login(@buyer)
    get "/api/my/notifications"
    assert_empty response.parsed_body["items"], "a draft is not shown"
    get "/api/my/announcements/#{id}"
    assert_response :not_found

    login_admin(@plain_admin)
    patch "/api/admin/announcements/#{id}", params: { body: "12月10日 2:00〜4:00 に行います" }, headers: HEADERS, as: :json
    assert_response :ok
    post "/api/admin/announcements/#{id}/publication", headers: HEADERS
    assert_response :created
    post "/api/admin/announcements/#{id}/publication", headers: HEADERS
    assert_response :conflict

    login(@buyer)
    get "/api/my/announcements/#{id}"
    detail = response.parsed_body["announcement"]
    assert_equal [ "メンテナンスのお知らせ", "12月10日 2:00〜4:00 に行います", nil ], detail.values_at("title", "body", "updated_at")

    travel 1.hour
    login_admin(@plain_admin)
    patch "/api/admin/announcements/#{id}", params: { title: "【更新】メンテナンスのお知らせ" }, headers: HEADERS, as: :json
    assert_response :ok
    login(@buyer)
    get "/api/my/notifications"
    item = response.parsed_body["items"].sole
    assert_equal [ "【更新】メンテナンスのお知らせ", true ], item.values_at("title", "read"), "latest text, still read"
    assert_equal (START + 1.hour).iso8601, item["updated_at"]

    newcomer = make_user("new-n@example.com", "新規N") # N8
    login(newcomer)
    get "/api/my/notifications"
    assert_equal [ id ], response.parsed_body["items"].map { |i| i["id"] }

    actions = AdminAuditLog.where(target_type: "Announcement", target_id: id).order(:id).pluck(:action, :admin_user_id)
    assert_equal [ [ "create_announcement", @plain_admin.id ], [ "update_announcement", @plain_admin.id ],
                   [ "publish_announcement", @plain_admin.id ], [ "update_announcement", @plain_admin.id ] ], actions
  end

  test "N5: validation, and guests / disabled operators are refused" do
    post "/api/admin/announcements", params: { title: "x", body: "y" }, headers: HEADERS, as: :json
    assert_response :unauthorized
    get "/api/my/notifications"
    assert_response :unauthorized

    login_admin(@plain_admin)
    post "/api/admin/announcements", params: { title: "", body: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("title")
    @plain_admin.update!(disabled_at: Time.current)
    get "/api/admin/announcements"
    assert_response :unauthorized
  end

  # ---- N9: withdrawn users ----
  test "N9: no new notifications for withdrawn users; erasure deletes their notifications and receipts" do
    announcement = publish_announcement!("全員へ")
    Notifier.send(:notify, @buyer, "program_purchased", { title: "A" }, "/my/programs")
    AnnouncementReceipt.for(@buyer, announcement).update!(read_at: Time.current)
    AnnouncementReceipt.for(@third, announcement).update!(read_at: Time.current)
    UserWithdrawal.new(@buyer).call!(kind: "self")

    assert_nil Notifier.send(:notify, @buyer, "program_purchased", { title: "B" }, "/my/programs")
    assert_equal 1, @buyer.notifications.count
    travel 1.year + 1.minute
    WithdrawnUserPurge.run
    assert_equal 0, Notification.where(user: @buyer).count
    assert_equal 0, AnnouncementReceipt.where(user: @buyer).count
    assert_equal 1, AnnouncementReceipt.where(user: @third).count, "other users' read state stays"
  end

  test "a failure while creating a notification never undoes the original operation" do
    original = Notification.method(:create!)
    Notification.define_singleton_method(:create!) { |*| raise ActiveRecord::StatementInvalid, "boom" }
    login(@buyer)
    begin
      post "/api/my/demo_orders", params: { demo_order: { program_id: @program.id, payment_method: "card" } }, headers: HEADERS, as: :json
    ensure
      Notification.singleton_class.send(:remove_method, :create!)
      Notification.define_singleton_method(:create!, original) unless Notification.respond_to?(:create!)
    end
    assert_response :created
    assert_equal 1, @buyer.demo_program_accesses.count
  end

  private
    def make_user(email, nickname)
      User.create!(email_address: email, password: "password", birth_date: "1990-01-01", training_started_on: "2015-01-01",
                   nickname: nickname, email_verified_at: Time.current)
    end

    def publish_announcement!(title, body: "本文")
      Announcement.create!(title: title, body: body, created_by: @admin, updated_by: @admin).tap { |a| a.publish!(@admin) }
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
