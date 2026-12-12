require "test_helper"

# 4-5 お知らせの対象・期間。
#   対象: 全員 / 購入したことがある人（デモ注文あり）/ 販売を始めたことがある人
#   期間: 配信開始（予約）・配信終了。終了後は一覧からも未読数からも消える。どちらも空なら今までどおり。
#   対象と期間は表示するときに判定する（利用者ごとにコピーしない・ジョブを使わない）。
class AnnouncementAudiencePeriodTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  ADMIN_PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 12, 10, 0, 0)

  setup do
    travel_to START
    @plain = make_user("plain-a@example.com", "一般A")
    @buyer = make_user("buyer-a@example.com", "購入者A")
    @seller = make_user("seller-a@example.com", "販売者A")
    @program = @seller.programs.create!(
      title: "対象の日", status: :published, published_at: Time.current, price: 1000,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5) ]) ]
    )
    DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 1.day.ago)
    @admin = AdminUser.create!(email_address: "a-admin@example.com", name: "運営A", password: ADMIN_PASSWORD)
  end

  test "each audience is shown only to its users, in the list, the unread count and the detail" do
    all = publish!("全員へ", audience: "all")
    buyers = publish!("購入者へ", audience: "buyers")
    sellers = publish!("販売者へ", audience: "sellers")

    expected = { @plain => [ all ], @buyer => [ all, buyers ], @seller => [ all, sellers ] }
    expected.each do |user, visible|
      login(user)
      get "/api/my/notifications"
      ids = response.parsed_body["items"].select { |i| i["type"] == "announcement" }.map { |i| i["id"] }
      assert_equal visible.map(&:id).sort, ids.sort, user.nickname
      get "/api/my/notifications/unread_count"
      assert_equal visible.size, response.parsed_body["unread_count"], user.nickname
      ([ all, buyers, sellers ] - visible).each do |hidden|
        get "/api/my/announcements/#{hidden.id}"
        assert_response :not_found, "#{user.nickname} #{hidden.title}"
        post "/api/my/announcements/#{hidden.id}/read", headers: HEADERS
        assert_response :not_found
      end
      post "/api/my/notifications/read_all", headers: HEADERS
      assert_equal 0, response.parsed_body["unread_count"]
      logout
    end
    assert_equal 0, AnnouncementReceipt.where(announcement: [ buyers, sellers ], user: @plain).count, "no copies for other users"
  end

  test "the audience is judged at display time: a user who buys or starts selling later sees it" do
    buyers = publish!("購入者へ", audience: "buyers")
    sellers = publish!("販売者へ", audience: "sellers")
    login(@plain)
    get "/api/my/notifications/unread_count"
    assert_equal 0, response.parsed_body["unread_count"]

    DemoProgramAccess.grant!(user: @plain, program: @program, purchased_at: Time.current)
    get "/api/my/notifications/unread_count"
    assert_equal 1, response.parsed_body["unread_count"]
    get "/api/my/announcements/#{buyers.id}"
    assert_response :ok

    # A program that started a sale and went back to draft still counts (status event)
    own = @plain.programs.create!(title: "下書きに戻した", status: :draft, price: 1000,
                                  days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "腕立て", sets: 3) ]) ])
    own.status_events.create!(from_status: "draft", to_status: "published", actor_type: "seller", user: @plain)
    get "/api/my/announcements/#{sellers.id}"
    assert_response :ok
  end

  test "a scheduled announcement appears at its start time by itself, and leaves the list and unread count at its end" do
    scheduled = publish!("予約", starts_at: START + 2.hours, ends_at: START + 1.day)
    assert_equal "scheduled", scheduled.reload.delivery_status
    login(@plain)
    get "/api/my/notifications/unread_count"
    assert_equal 0, response.parsed_body["unread_count"]
    get "/api/my/announcements/#{scheduled.id}"
    assert_response :not_found

    travel_to START + 2.hours
    assert_equal "delivering", scheduled.reload.delivery_status
    get "/api/my/notifications"
    item = response.parsed_body["items"].sole
    assert_equal scheduled.id, item["id"]
    assert_equal (START + 2.hours).iso8601, item["created_at"], "shown with the start time"
    get "/api/my/notifications/unread_count"
    assert_equal 1, response.parsed_body["unread_count"]

    travel_to START + 1.day
    assert_equal "ended", scheduled.reload.delivery_status
    get "/api/my/notifications"
    assert_empty response.parsed_body["items"]
    get "/api/my/notifications/unread_count"
    assert_equal 0, response.parsed_body["unread_count"]
    get "/api/my/announcements/#{scheduled.id}"
    assert_response :not_found
  end

  test "operators set the audience and period, see 予約中・配信中・終了・取り消し済み, and the end must be after the start" do
    login_admin
    post "/api/admin/announcements", headers: HEADERS, as: :json,
         params: { title: "期間が逆", body: "本文", starts_at: (START + 1.day).iso8601, ends_at: START.iso8601 }
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("ends_at")
    post "/api/admin/announcements", headers: HEADERS, as: :json, params: { title: "対象が不正", body: "本文", audience: "everyone" }
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("audience")

    post "/api/admin/announcements", headers: HEADERS, as: :json,
         params: { title: "予約のお知らせ", body: "本文", audience: "sellers", starts_at: (START + 1.hour).iso8601, ends_at: "" }
    assert_response :created
    created = response.parsed_body["announcement"]
    assert_equal [ "sellers", "販売を始めたことがある人", nil, "draft", "下書き" ],
                 created.values_at("audience", "audience_label", "ends_at", "delivery_status", "delivery_status_label")
    post "/api/admin/announcements/#{created['id']}/publication", headers: HEADERS
    assert_response :created
    assert_includes response.parsed_body["message"], "配信を予約しました"
    assert_includes response.parsed_body["message"], "販売を始めたことがある人"

    publish!("配信中")
    publish!("終了", starts_at: START - 2.days, ends_at: START - 1.day)
    retracted = publish!("取り消し")
    retracted.retract!(admin: @admin, reason: "誤り")

    get "/api/admin/announcements"
    labels = response.parsed_body["announcements"].to_h { |a| [ a["title"], a["delivery_status_label"] ] }
    assert_equal({ "予約のお知らせ" => "予約中", "配信中" => "配信中", "終了" => "終了", "取り消し" => "取り消し済み" }, labels)
    { "scheduled" => [ "予約のお知らせ" ], "delivering" => [ "配信中" ], "ended" => [ "終了" ], "retracted" => [ "取り消し" ] }.each do |status, titles|
      get "/api/admin/announcements", params: { status: status }
      assert_equal titles, response.parsed_body["announcements"].map { |a| a["title"] }, status
    end

    patch "/api/admin/announcements/#{created['id']}", params: { starts_at: "" }, headers: HEADERS, as: :json
    assert_response :ok
    assert_equal "delivering", response.parsed_body["announcement"]["delivery_status"]
  end

  test "existing announcements (no audience or period given) stay as before: everyone, from publishing on" do
    old = Announcement.create!(title: "以前のお知らせ", body: "本文", created_by: @admin, updated_by: @admin)
    old.publish!(@admin)
    assert_equal [ "all", nil, nil ], [ old.audience, old.starts_at, old.ends_at ]
    [ @plain, @buyer, @seller ].each do |user|
      assert_includes Announcement.visible_to(user), old
    end
  end

  private
    def make_user(email, nickname)
      User.create!(email_address: email, password: "password", birth_date: "1990-01-01", training_started_on: "2015-01-01",
                   nickname: nickname, email_verified_at: Time.current)
    end

    def publish!(title, audience: "all", starts_at: nil, ends_at: nil)
      Announcement.create!(title: title, body: "本文", audience: audience, starts_at: starts_at, ends_at: ends_at,
                           created_by: @admin, updated_by: @admin).tap { |a| a.publish!(@admin) }
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def logout
      delete "/api/session", headers: HEADERS
    end

    def login_admin
      post "/api/admin/session", params: { email_address: @admin.email_address, password: ADMIN_PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
