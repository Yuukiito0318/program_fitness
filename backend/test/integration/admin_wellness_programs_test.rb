require "test_helper"

# ダイエット・健康系（D1）: 段階C（運営の画面）。商品管理の一覧・詳細・絞り込み・CSV と、購入・販売履歴の購入時点のジャンル。
class AdminWellnessProgramsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    @seller = users(:two)
    @buyer = users(:one)
    @diet = @seller.programs.create!(
      title: "歩く日", genre: "diet", category: "cardio", price: 1200, status: :published, published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1", meal_note: "夜は野菜", exercises: [
        ProgramExercise.new(position: 1, name: "ウォーキング", duration_minutes: 30, distance_km: 2.5)
      ]) ]
    )
    @training = @seller.programs.create!(title: "脚の日", category: "power", price: 3000, status: :published, published_at: Time.current)
    @admin = AdminUser.create!(email_address: "wellness-admin@example.com", name: "運営W", password: PASSWORD, csv_export_access: true)
    post "/api/admin/session", params: { email_address: @admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "the product list shows and filters by genre; the detail shows the genre, time, distance and meal note" do
    get "/api/admin/programs"
    rows = response.parsed_body["programs"].to_h { |p| [ p["title"], p["genre_label"] ] }
    assert_equal({ "歩く日" => "ダイエット", "脚の日" => "筋トレ" }, rows)

    get "/api/admin/programs", params: { genre: "diet" }
    assert_equal [ "歩く日" ], response.parsed_body["programs"].map { |p| p["title"] }
    get "/api/admin/programs", params: { genre: "training" }
    assert_equal [ "脚の日" ], response.parsed_body["programs"].map { |p| p["title"] }

    get "/api/admin/programs/#{@diet.id}"
    detail = response.parsed_body["program"]
    assert_equal "ダイエット", detail["genre_label"]
    day = detail["days"].sole
    assert_equal "夜は野菜", day["meal_note"]
    assert_equal [ 30, 2.5 ], day["exercises"].sole.values_at("duration_minutes", "distance_km")
  end

  test "the product CSV has the genre column and keeps the genre filter" do
    get "/api/admin/programs/export", params: { genre: "diet" }, headers: HEADERS
    assert_response :success
    rows = csv_rows
    genre_index = rows[0].index("ジャンル")
    assert genre_index, rows[0].inspect
    assert_equal [ [ "歩く日", "ダイエット" ] ], rows[1..].map { |r| [ r[1], r[genre_index] ] }
    assert_equal({ "genre" => "diet" }, AdminAuditLog.where(action: "export_csv").last.metadata["conditions"].slice("genre"))
  end

  test "orders show the purchase-time genre; orders made before genres existed are 筋トレ" do
    order = DemoProgramAccess.grant!(user: @buyer, program: @diet)
    old = DemoProgramAccess.grant!(user: @buyer, program: @training)
    old.update_columns(snapshot: old.snapshot.except("genre"))

    get "/api/admin/orders/#{order.id}"
    assert_equal [ "diet", "ダイエット" ], response.parsed_body["order"]["program"].values_at("genre", "genre_label")
    get "/api/admin/orders/#{old.id}"
    assert_equal [ "training", "筋トレ" ], response.parsed_body["order"]["program"].values_at("genre", "genre_label")

    get "/api/admin/orders/export", headers: HEADERS
    rows = csv_rows
    index = rows[0].index("ジャンル（購入時点）")
    assert_equal %w[ダイエット 筋トレ].sort, rows[1..].map { |r| r[index] }.sort
  end

  private
    # The values here have no commas or quotes, so splitting is enough (the csv gem is not in the bundle).
    def csv_rows
      response.body.dup.force_encoding("UTF-8").delete_prefix("\uFEFF").split("\r\n").map { |line| line.split(",", -1) }
    end
end
