require "test_helper"

# Reviews (spec 4章 + decisions V1-V8). Time is frozen with travel_to.
class ReviewsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  PURCHASED = Time.zone.local(2026, 11, 1, 23, 50, 0) # JST
  AFTER_WAIT = Time.zone.local(2026, 11, 20, 12, 0, 0)

  setup do
    travel_to PURCHASED
    @buyer = users(:one)
    @buyer.update!(nickname: "購入太郎")
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    @other = User.create!(email_address: "other-buyer@example.com", password: "password", birth_date: "1990-01-01",
                          training_started_on: "2015-01-01", nickname: "別の購入者")
    @program = @seller.programs.create!(title: "脚の日", status: :published, published_at: Time.current, price: 3000)
    @access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    @admin = AdminUser.create!(email_address: "review-admin@example.com", name: "運営R", password: PASSWORD)
    @admin_pi = AdminUser.create!(email_address: "review-admin-pi@example.com", name: "運営PI", password: PASSWORD,
                                  personal_info_access: true)
  end

  # ---- V1: 購入完了日（日本時間）の10日後の 0:00 から投稿できる ----
  test "V1: purchased 11/1 23:50 JST → refused at 11/10 23:59, accepted at 11/11 00:00" do
    assert_equal Time.zone.local(2026, 11, 11, 0, 0, 0), Review.available_at(@access.purchased_at)

    travel_to Time.zone.local(2026, 11, 10, 23, 59, 59)
    login_user(@buyer)
    get review_path
    state = response.parsed_body["review_state"]
    assert_not state["can_post"]
    assert_equal "not_yet", state["code"]
    assert_equal "2026-11-11", state["available_on"]
    assert_match "11月11日から投稿できます", state["message"]
    post review_path, params: { review: { rating: 5, body: "良い" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "not_yet", response.parsed_body["code"]

    travel_to Time.zone.local(2026, 11, 11, 0, 0, 0)
    login_user(@buyer)
    post review_path, params: { review: { rating: 5, body: "良い" } }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "V1: a purchase just after midnight JST counts from that date" do
    travel_to Time.zone.local(2026, 11, 2, 0, 10, 0)
    access = DemoProgramAccess.grant!(user: @other, program: @program)
    assert_equal Time.zone.local(2026, 11, 12, 0, 0, 0), Review.available_at(access.purchased_at)
    assert_not Review.posting_state(access, Time.zone.local(2026, 11, 11, 23, 59, 59))[:ok]
    assert Review.posting_state(access, Time.zone.local(2026, 11, 12, 0, 0, 0))[:ok]
  end

  # ---- V2: 星1〜5（必須）＋本文（必須・700文字）。平均と件数 ----
  test "V2: validation, and the public average and count" do
    travel_to AFTER_WAIT
    login_user(@buyer)
    [ { rating: 0, body: "x" }, { rating: 6, body: "x" }, { rating: "", body: "x" }, { rating: "3.5", body: "x" } ].each do |p|
      post review_path, params: { review: p }, headers: HEADERS, as: :json
      assert_response :unprocessable_content, p.inspect
      assert response.parsed_body["errors"].key?("rating"), p.inspect
    end
    [ "", "  ", "あ" * 701 ].each do |body|
      post review_path, params: { review: { rating: 3, body: body } }, headers: HEADERS, as: :json
      assert_response :unprocessable_content
      assert response.parsed_body["errors"].key?("body")
    end
    assert_equal 0, Review.count

    post review_path, params: { review: { rating: 5, body: "あ" * 700 } }, headers: HEADERS, as: :json
    assert_response :created

    other_access = DemoProgramAccess.grant!(user: @other, program: @program, purchased_at: PURCHASED)
    login_user(@other)
    post "/api/my/purchases/#{other_access.id}/review", params: { review: { rating: 4, body: "まあまあ" } }, headers: HEADERS, as: :json
    assert_response :created

    get "/api/programs/#{@program.id}/reviews"
    assert_equal({ "count" => 2, "average" => 4.5 }, response.parsed_body["summary"])
    third = User.create!(email_address: "third-r@example.com", password: "password", birth_date: "1990-01-01", training_started_on: "2015-01-01")
    Review.create!(demo_program_access: DemoProgramAccess.grant!(user: third, program: @program, purchased_at: PURCHASED),
                   program: @program, user: third, rating: 4, body: "普通")
    get "/api/programs/#{@program.id}/reviews"
    assert_equal({ "count" => 3, "average" => 4.3 }, response.parsed_body["summary"])

    get "/api/programs/#{@program.id + 999}/reviews"
    assert_response :not_found
  end

  test "public API never includes email addresses or order numbers" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 5, body: "最高")
    get "/api/programs/#{@program.id}/reviews"
    assert_response :ok
    review = response.parsed_body["reviews"].first
    assert_equal "購入太郎", review["nickname"]
    assert_not_includes response.body, @buyer.email_address
    assert_not_includes response.body, @access.order_number
    assert_not review.key?("user_id")
  end

  # ---- V3: 本人は編集できる（編集済み）。他人は編集・削除できない ----
  test "V3: the author edits (edited flag); other users cannot read, edit or delete it" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 3, body: "初回")
    travel 1.hour
    patch review_path, params: { review: { rating: 4, body: "追記しました" } }, headers: HEADERS, as: :json
    assert_response :ok
    own = response.parsed_body["review_state"]["review"]
    assert_equal [ 4, "追記しました", true ], own.values_at("rating", "body", "edited")
    assert_equal Time.current.iso8601, own["edited_at"]
    get "/api/programs/#{@program.id}/reviews"
    assert response.parsed_body["reviews"].first["edited"]

    login_user(@other)
    get review_path
    assert_response :not_found
    patch review_path, params: { review: { rating: 1, body: "改ざん" } }, headers: HEADERS, as: :json
    assert_response :not_found
    delete review_path, headers: HEADERS
    assert_response :not_found
    post review_path, params: { review: { rating: 1, body: "他人の注文" } }, headers: HEADERS, as: :json
    assert_response :not_found
    post "/api/my/purchases/0/review", params: { review: { rating: 1, body: "存在しない" } }, headers: HEADERS, as: :json
    assert_response :not_found
    assert_equal "追記しました", Review.sole.body
  end

  # ---- V4: 表示中は1注文1件。本人削除後は再投稿可、運営削除後は不可 ----
  test "V4: re-post after the author deletes; never after an operator removes; never two shown reviews" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 2, body: "一回目")
    post review_path, params: { review: { rating: 5, body: "二回目" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "already_reviewed", response.parsed_body["code"]
    assert_raises(ActiveRecord::RecordNotUnique) do
      Review.create!(demo_program_access: @access, program: @program, user: @buyer, rating: 1, body: "DBでも拒否")
    end

    delete review_path, headers: HEADERS
    assert_response :ok
    assert Review.sole.deleted_by_author_at
    post review_path, params: { review: { rating: 5, body: "書き直し" } }, headers: HEADERS, as: :json
    assert_response :created

    login_admin(@admin)
    post "/api/admin/reviews/#{Review.active.sole.id}/removal", params: { removal_reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :ok

    login_user(@buyer)
    get review_path
    assert_equal "removed_by_admin", response.parsed_body["review_state"]["code"]
    post review_path, params: { review: { rating: 5, body: "再投稿" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "removed_by_admin", response.parsed_body["code"]
  end

  # ---- V5: 返金審査中は投稿・編集できない（本人削除は可）。却下後はできる ----
  test "V5: under refund review no posting / editing, deleting is allowed; after rejection both work again" do
    travel_to AFTER_WAIT
    judge = AdminUser.create!(email_address: "review-judge@example.com", name: "判断", password: PASSWORD, refund_decision_access: true)
    other_access = DemoProgramAccess.grant!(user: @other, program: @program, purchased_at: PURCHASED)
    post_review!(@other, other_access, rating: 4, body: "審査前に投稿")

    RefundRequest.create_exception!(access: @access, reason: "r", exception_reason: "e", admin: judge)
    refund2 = RefundRequest.create_exception!(access: other_access, reason: "r", exception_reason: "e", admin: judge)

    login_user(@buyer)
    get review_path
    assert_equal "refund_review", response.parsed_body["review_state"]["code"]
    post review_path, params: { review: { rating: 5, body: "審査中" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "refund_review", response.parsed_body["code"]

    login_user(@other)
    path = "/api/my/purchases/#{other_access.id}/review"
    get path
    assert_not response.parsed_body["review_state"]["can_edit"]
    assert response.parsed_body["review_state"]["can_delete"]
    patch path, params: { review: { rating: 1, body: "審査中に編集" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "審査前に投稿", Review.sole.body

    refund2.respond_by_seller!(opinion: "意見")
    refund2.decide!(admin: judge, decision: "rejected", reason: "却下")
    patch path, params: { review: { rating: 5, body: "却下後に編集" } }, headers: HEADERS, as: :json
    assert_response :ok

    # The buyer's own refund is rejected too: posting becomes possible again
    refund_request = @access.refund_request
    login_user(@buyer)
    refund_request.respond_by_seller!(opinion: "意見")
    refund_request.decide!(admin: judge, decision: "rejected", reason: "却下")
    post review_path, params: { review: { rating: 3, body: "却下後に投稿" } }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "V5: the author can delete a review while the refund is under review" do
    travel_to AFTER_WAIT
    judge = AdminUser.create!(email_address: "review-judge2@example.com", name: "判断2", password: PASSWORD, refund_decision_access: true)
    post_review!(@buyer, @access, rating: 4, body: "削除予定")
    RefundRequest.create_exception!(access: @access, reason: "r", exception_reason: "e", admin: judge)
    delete review_path, headers: HEADERS
    assert_response :ok
    assert Review.sole.deleted_by_author_at
  end

  # ---- V6: 返金完了で自動的に非表示（平均・件数からも除外。データは残す） ----
  test "V6: refunded orders' reviews disappear from the public list and the average; operators see them as hidden" do
    travel_to AFTER_WAIT
    judge = AdminUser.create!(email_address: "review-judge3@example.com", name: "判断3", password: PASSWORD, refund_decision_access: true)
    post_review!(@buyer, @access, rating: 1, body: "返金予定")
    other_access = DemoProgramAccess.grant!(user: @other, program: @program, purchased_at: PURCHASED)
    post_review!(@other, other_access, rating: 5, body: "残る")

    refund = RefundRequest.create_exception!(access: @access, reason: "r", exception_reason: "e", admin: judge)
    refund.respond_by_seller!(opinion: "意見")
    refund.decide!(admin: judge, decision: "approved", reason: "承認")

    get "/api/programs/#{@program.id}/reviews"
    assert_equal({ "count" => 1, "average" => 5.0 }, response.parsed_body["summary"])
    assert_equal [ "残る" ], response.parsed_body["reviews"].map { |r| r["body"] }

    login_user(@buyer)
    get review_path
    assert_equal "refunded", response.parsed_body["review_state"]["code"]
    assert_not response.parsed_body["review_state"]["can_edit"]

    login_admin(@admin)
    get "/api/admin/reviews", params: { status: "hidden_refunded" }
    assert_equal [ "返金予定" ], response.parsed_body["reviews"].map { |r| r["body"] }
    assert_equal "返金完了のため非表示", response.parsed_body["reviews"].first["status_label"]
    get "/api/admin/reviews", params: { status: "visible" }
    assert_equal [ "残る" ], response.parsed_body["reviews"].map { |r| r["body"] }
    assert_equal 2, Review.count, "data is kept"
  end

  # ---- V7: 運営は理由必須で削除（論理削除）。二重削除不可。操作履歴 ----
  test "V7: removal needs a reason, cannot happen twice, keeps the record, and is audited" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 1, body: "違反内容")
    review = Review.sole

    login_admin(@admin)
    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: " " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("removal_reason")
    assert_nil review.reload.removed_at

    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: "誹謗中傷" }, headers: HEADERS, as: :json
    assert_response :ok
    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: "二回目" }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "誹謗中傷", review.reload.removal_reason

    get "/api/admin/reviews/#{review.id}"
    detail = response.parsed_body["review"]
    assert_equal [ "removed", "違反内容", 1, "運営R", "誹謗中傷" ], detail.values_at("status", "body", "rating", "removed_by", "removal_reason")
    assert detail["removed_at"]
    assert_not detail["removable"]
    assert AdminAuditLog.exists?(admin_user: @admin, action: "remove_review", target: review)
    assert AdminAuditLog.exists?(admin_user: @admin, action: "view_review", target: review)

    get "/api/programs/#{@program.id}/reviews"
    assert_equal 0, response.parsed_body["summary"]["count"]
    assert_nil response.parsed_body["summary"]["average"]
  end

  # ---- V8: 有効な運営者は全員閲覧・削除できる。個人情報は personal_info_access のみ ----
  test "V8: access control and personal information for operators" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 4, body: "内容")
    review = Review.sole

    get "/api/admin/reviews"
    assert_response :unauthorized, "a user login is not an operator login"
    delete "/api/session", headers: HEADERS
    get "/api/admin/reviews"
    assert_response :unauthorized

    login_admin(@admin)
    get "/api/admin/reviews"
    assert_response :ok
    assert_not_includes response.body, @buyer.email_address
    assert_not_includes response.body, @seller.email_address
    get "/api/admin/reviews", params: { author: @buyer.email_address }
    assert_empty response.parsed_body["reviews"], "no email search without the permission"
    get "/api/admin/reviews/#{review.id}"
    assert_nil response.parsed_body["review"]["author"]["email_address"]
    assert_equal({ "personal_info" => false }, AdminAuditLog.where(action: "view_review").last.metadata)

    login_admin(@admin_pi)
    get "/api/admin/reviews/#{review.id}"
    assert_equal @buyer.email_address, response.parsed_body["review"]["author"]["email_address"]
    get "/api/admin/reviews", params: { author: @buyer.email_address }
    assert_equal [ review.id ], response.parsed_body["reviews"].map { |r| r["id"] }
    # Any enabled operator may remove (no extra permission)
    post "/api/admin/reviews/#{review.id}/removal", params: { removal_reason: "規約違反" }, headers: HEADERS, as: :json
    assert_response :ok
  end

  test "disabled operators are refused" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 4, body: "内容")
    login_admin(@admin)
    @admin.update!(disabled_at: Time.current)
    get "/api/admin/reviews"
    assert_response :unauthorized
    post "/api/admin/reviews/#{Review.sole.id}/removal", params: { removal_reason: "x" }, headers: HEADERS, as: :json
    assert_response :unauthorized
    assert_nil Review.sole.removed_at
  end

  test "admin filters" do
    travel_to AFTER_WAIT
    post_review!(@buyer, @access, rating: 5, body: "A")
    other_access = DemoProgramAccess.grant!(user: @other, program: @program, purchased_at: PURCHASED)
    post_review!(@other, other_access, rating: 2, body: "B")
    login_admin(@admin)
    {
      { program: "脚" } => %w[B A], { program: "腕" } => [], { author: "太郎" } => %w[A], { author_id: @other.id } => %w[B],
      { seller: "花子" } => %w[B A], { seller: "太郎" } => [], { rating: 2 } => %w[B], { status: "visible" } => %w[B A],
      { status: "removed" } => [], { posted_from: Date.current.iso8601 } => %w[B A], { posted_to: (Date.current - 1).iso8601 } => []
    }.each do |filter, bodies|
      get "/api/admin/reviews", params: filter
      assert_equal bodies, response.parsed_body["reviews"].map { |r| r["body"] }, filter.inspect
    end
  end

  test "outside development / test there are no demo orders, so no review can be posted" do
    travel_to AFTER_WAIT
    login_user(@buyer)
    with_demo_disabled do
      get review_path
      assert_response :not_found
      post review_path, params: { review: { rating: 5, body: "本番" } }, headers: HEADERS, as: :json
      assert_response :not_found
    end
    assert_equal 0, Review.count
  end

  private
    def review_path = "/api/my/purchases/#{@access.id}/review"

    def post_review!(user, access, rating:, body:)
      login_user(user)
      post "/api/my/purchases/#{access.id}/review", params: { review: { rating: rating, body: body } }, headers: HEADERS, as: :json
      assert_response :created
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

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
