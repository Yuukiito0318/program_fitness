require "test_helper"

# 段階2：販売者ページ（2-1）・ホームのおすすめ（2-2）・分割法の絞り込み（2-3）
class SellersAndRecommendationsTest < ActionDispatch::IntegrationTest
  setup do
    @buyer = users(:one)
    @seller = users(:two)
    @seller.update!(nickname: "販売花子", bio: "よろしく")
    @program = on_sale("脚の日", split_method: "上下分割")
  end

  # ---- 2-1 ----
  test "seller page: profile, programs on sale, review average and count; no user id, email or sales figures" do
    suspended = on_sale("停止した商品")
    review!(@program, 5)
    review!(@program, 4)
    hidden = review!(@program, 1)
    hidden.delete_by_author!
    review!(suspended, 1) # not on sale: not counted and not listed
    suspended.update_columns(status: "suspended")

    get "/api/sellers/#{@seller.public_id}"
    assert_response :ok
    body = response.parsed_body
    assert_equal %w[avatar_url bio nickname public_id training_years withdrawn], body["seller"].keys.sort
    assert_equal "販売花子", body["seller"]["nickname"]
    assert_equal({ "programs_count" => 1, "reviews" => { "count" => 2, "average" => 4.5 } }, body["stats"])
    assert_equal [ "脚の日" ], body["programs"].map { |p| p["title"] }
    assert_no_private_data(response.body)

    get "/api/sellers/#{@seller.public_id}/reviews"
    assert_response :ok
    assert_equal [ 4, 5 ], response.parsed_body["reviews"].map { |r| r["rating"] }, "newest first"
    assert_equal({ "id" => @program.id, "title" => "脚の日" }, response.parsed_body["reviews"].first["program"])
    assert_no_private_data(response.body)
  end

  test "seller page reviews are paged" do
    (Review::PER_PAGE + 1).times { review!(@program, 3) }
    get "/api/sellers/#{@seller.public_id}/reviews"
    assert_equal [ 20, 21, 2 ], [ response.parsed_body["reviews"].size, *response.parsed_body.values_at("total", "total_pages") ]
    get "/api/sellers/#{@seller.public_id}/reviews?page=2"
    assert_equal 1, response.parsed_body["reviews"].size
  end

  test "seller page is 404: unknown id, user id, nothing on sale, suspended account, withdrawn" do
    [ "unknown", @seller.id, @buyer.public_id ].each { |id| assert_not_found(id) }

    @program.update_columns(status: "suspended")
    assert_not_found(@seller.public_id)
    @program.update_columns(status: "published")

    admin = AdminUser.create!(email_address: "a@example.com", name: "運営", password: "admin-password-123")
    suspension = AccountSuspension.create!(user: @seller, suspended_by: admin, user_reason: "理由", starts_at: 1.hour.ago)
    assert_not_found(@seller.public_id)
    get "/api/programs/#{@program.id}"
    assert_nil response.parsed_body["program"]["creator"]["public_id"], "no link to a page that is not shown"
    suspension.update_columns(ends_at: 1.minute.ago)
    get "/api/sellers/#{@seller.public_id}"
    assert_response :ok

    @seller.update_columns(withdrawn_at: Time.current)
    assert_not_found(@seller.public_id)
  end

  test "the public detail links to the seller page by public_id" do
    get "/api/programs/#{@program.id}"
    assert_equal @seller.public_id, response.parsed_body["program"]["creator"]["public_id"]
    assert_no_private_data(response.body)
  end

  # ---- 2-2 ----
  test "recommended: 3 or more shown reviews, by average then count, at most 6" do
    two = on_sale("レビュー2件")
    2.times { review!(two, 5) }
    low = on_sale("平均3")
    3.times { review!(low, 3) }
    high_three = on_sale("平均4が3件")
    3.times { review!(high_three, 4) }
    high_four = on_sale("平均4が4件")
    4.times { review!(high_four, 4) }
    stopped = on_sale("販売停止")
    3.times { review!(stopped, 5) }
    stopped.update_columns(status: "suspended")
    refunded = on_sale("返金で2件になる")
    reviews = Array.new(3) { review!(refunded, 5) }
    refund!(reviews.first.demo_program_access)

    get "/api/programs/recommended"
    assert_response :ok
    programs = response.parsed_body["programs"]
    assert_equal [ "平均4が4件", "平均4が3件", "平均3" ], programs.map { |p| p["title"] }
    assert_equal({ "count" => 4, "average" => 4.0 }, programs.first["review_summary"])

    5.times { |i| p = on_sale("追加#{i}"); 3.times { review!(p, 5) } }
    get "/api/programs/recommended"
    assert_equal 6, response.parsed_body["programs"].size
  end

  test "recommended: empty without enough reviews; the numbers follow the single setting" do
    2.times { review!(@program, 5) }
    get "/api/programs/recommended"
    assert_empty response.parsed_body["programs"]

    settings = Rails.application.config.x.recommended_programs
    original = settings.min_reviews
    settings.min_reviews = 2
    get "/api/programs/recommended"
    assert_equal 1, response.parsed_body["programs"].size
  ensure
    settings.min_reviews = original if original
  end

  # ---- 2-3 ----
  test "search by split method (partial match; wildcards are literal), combined with other filters" do
    on_sale("全身の日", split_method: "全身法", category: "power")
    on_sale("分割なし", split_method: nil)
    assert_equal [ "脚の日" ], search(split_method: "上下")
    assert_equal [ "全身の日" ], search(split_method: "全身", category: "power")
    assert_empty search(split_method: "全身", category: "balance")
    assert_empty search(split_method: "%")
    assert_equal 3, search(split_method: " ").size
  end

  private
    def on_sale(title, **attrs)
      @seller.programs.create!(title: title, price: 3000, status: :published, published_at: Time.current, **attrs)
    end

    # A shown review on its own order (one buyer per review).
    def review!(program, rating)
      @n = (@n || 0) + 1
      user = User.create!(email_address: "r#{@n}@example.com", password: "password", nickname: "R#{@n}",
                          birth_date: "1990-01-01", training_started_on: "2015-01-01")
      access = DemoProgramAccess.grant!(user: user, program: program, purchased_at: 11.days.ago)
      Review.create!(demo_program_access: access, program: program, user: user, rating: rating, body: "本文")
    end

    def refund!(access)
      RefundRequest.create!(demo_program_access: access, buyer: access.user, seller: access.seller, status: "refunded",
                            reason: "理由", requested_at: Time.current, seller_deadline_at: Time.current)
    end

    def search(**params)
      get "/api/programs", params: params
      assert_response :ok
      response.parsed_body["programs"].map { |p| p["title"] }
    end

    def assert_not_found(public_id)
      [ "", "/reviews" ].each do |path|
        get "/api/sellers/#{public_id}#{path}"
        assert_response :not_found
        assert_equal "販売者が見つかりません。", response.parsed_body["error"]
      end
    end

    def assert_no_private_data(json)
      assert_no_match(/user_id|seller_id|email|birth|buyers|sales|order/, json)
      assert_no_match(/example\.com/, json)
    end
end
