require "test_helper"

# Sale start (final check) / suspend / resume / return to draft by the seller (decisions S1-S6).
class ProgramSalesTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze

  setup do
    travel_to Time.zone.local(2026, 12, 1, 10, 0, 0)
    @seller = User.create!(email_address: "seller-s@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "販売者S", email_verified_at: Time.current)
    @buyer = users(:one)
    @buyer.update!(email_verified_at: Time.current)
    @program = complete_program(@seller)
  end

  # ---- S1: 本人確認（デモ） ----
  test "S1: identity verification demo can be completed and revoked in development / test; 404 and unsavable elsewhere" do
    login(@seller)
    post "/api/my/identity_verification_demo", headers: HEADERS
    assert_response :ok
    assert_equal "verified_demo", response.parsed_body["user"]["seller_requirements"]["identity_verification"]["status"]
    assert @seller.reload.identity_verified?
    delete "/api/my/identity_verification_demo", headers: HEADERS
    assert_response :ok
    assert_equal "unverified", response.parsed_body["user"]["seller_requirements"]["identity_verification"]["status"]
    assert_not @seller.reload.identity_verified?

    with_demo_disabled do
      post "/api/my/identity_verification_demo", headers: HEADERS
      assert_response :not_found
      delete "/api/session", headers: HEADERS
      post "/api/my/identity_verification_demo", headers: HEADERS
      assert_response :not_found, "404 even without login"
      assert_not @seller.update(identity_verified_demo_at: Time.current), "the model refuses to save it"
      assert_equal "not_available", @seller.reload.identity_verification_status
    end
    assert_nil @seller.reload.identity_verified_demo_at
  end

  # ---- S3: 販売開始の条件 ----
  test "S3: with every condition met and the agreement, the sale starts and the change is recorded" do
    login(@seller)
    get sale_path
    body = response.parsed_body
    assert_not body["can_start_sale"]
    assert_equal [ "identity_verified" ], body["start_checks"].reject { |c| c["met"] }.map { |c| c["key"] }

    post "/api/my/identity_verification_demo", headers: HEADERS
    get sale_path
    assert response.parsed_body["can_start_sale"]

    post sale_path, params: { agreed: false }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "agreed" ], failed_keys
    assert @program.reload.draft?

    post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :ok
    @program.reload
    assert @program.published?
    assert_equal Time.current, @program.published_at
    assert_includes Program.search({}), @program
    event = @program.status_events.sole
    assert_equal [ "seller", @seller.id, "draft", "published" ], [ event.actor_type, event.user_id, event.from_status, event.to_status ]
    assert_equal Time.current, event.created_at
  end

  test "S3: each unmet condition is refused and the status does not change" do
    verify_identity!(@seller)

    # Not the owner: the program is not found
    login(@buyer)
    post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :not_found

    login(@seller)
    @seller.update!(email_verified_at: nil)
    assert_refused_start([ "email_verified" ])
    @seller.update!(email_verified_at: Time.current)

    @seller.update_columns(identity_verified_demo_at: nil)
    assert_refused_start([ "identity_verified" ])
    @seller.update_columns(identity_verified_demo_at: Time.current)

    @program.update_columns(description: nil)
    assert_refused_start([ "missing_items" ])
    @program.update_columns(description: "内容")

    @program.update_columns(price: 50) # below 100 JPY: fails the existing validation
    assert_refused_start([ "valid" ])
    @program.update_columns(price: 3000)

    post sale_path, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "agreed" ], failed_keys

    young = User.create!(email_address: "young-s@example.com", password: "password", birth_date: 17.years.ago.to_date,
                         training_started_on: 4.years.ago.to_date, email_verified_at: Time.current)
    novice = User.create!(email_address: "novice-s@example.com", password: "password", birth_date: "1990-01-01",
                          training_started_on: 2.years.ago.to_date, email_verified_at: Time.current)
    { young => "age", novice => "training_years" }.each do |user, key|
      verify_identity!(user)
      @program = complete_program(user)
      login(user)
      assert_refused_start([ key ])
    end
    assert_equal 0, ProgramStatusEvent.count
  end

  # ---- S4: 購入者0人なら下書きに戻せる ----
  test "S4: with no buyers, a program on sale or suspended returns to draft and can be edited again" do
    start_sale!
    post "#{sale_path}/return_to_draft", headers: HEADERS
    assert_response :ok
    assert @program.reload.draft?
    assert_nil @program.published_at
    patch "/api/my/programs/#{@program.id}", params: { program: { title: "改訂版" } }, headers: HEADERS, as: :json
    assert_response :ok

    post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
    post "#{sale_path}/suspend", headers: HEADERS
    post "#{sale_path}/return_to_draft", headers: HEADERS
    assert_response :ok
    assert @program.reload.draft?
    assert_equal [ %w[draft published], %w[published draft], %w[draft published], %w[published suspended], %w[suspended draft] ],
                 @program.status_events.map { |e| [ e.from_status, e.to_status ] }
  end

  test "S4: any demo order (including refunded or revoked ones) blocks returning to draft and editing in every status" do
    start_sale!
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    access.revoke!

    post "#{sale_path}/return_to_draft", headers: HEADERS
    assert_response :conflict
    assert_match "購入者がいる", response.parsed_body["error"]
    get "/api/my/programs/#{@program.id}"
    assert_equal 1, response.parsed_body["program"]["buyers_count"]
    assert_not response.parsed_body["program"]["can_return_to_draft"]

    patch "/api/my/programs/#{@program.id}", params: { program: { title: "改ざん" } }, headers: HEADERS, as: :json
    assert_response :conflict
    delete "/api/my/programs/#{@program.id}", headers: HEADERS
    assert_response :conflict

    post "#{sale_path}/suspend", headers: HEADERS
    post "#{sale_path}/return_to_draft", headers: HEADERS
    assert_response :conflict
    patch "/api/my/programs/#{@program.id}", params: { program: { title: "改ざん" } }, headers: HEADERS, as: :json
    assert_response :conflict
    assert_equal "脚の日", @program.reload.title
    assert @program.suspended?
  end

  test "S4: a refunded order also counts as a buyer" do
    start_sale!
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)
    judge = AdminUser.create!(email_address: "sale-judge@example.com", name: "判断", password: "admin-password-123", refund_decision_access: true)
    refund = RefundRequest.submit_by_buyer!(access: access, reason: "r")
    refund.respond_by_seller!(opinion: "o")
    refund.decide!(admin: judge, decision: "approved", reason: "承認")
    assert access.reload.refund_request.refunded?

    post "#{sale_path}/return_to_draft", headers: HEADERS
    assert_response :conflict
  end

  # ---- S5: 販売停止 ----
  test "S5: a suspended program leaves search, public detail, favorites and purchase; existing buyers keep viewing and recording" do
    start_sale!
    access = DemoProgramAccess.grant!(user: @buyer, program: @program)

    post "#{sale_path}/suspend", headers: HEADERS
    assert_response :ok
    assert @program.reload.suspended?
    assert_not_includes Program.search({}), @program

    get "/api/programs/#{@program.id}"
    assert_response :not_found
    get "/api/programs/#{@program.id}/reviews"
    assert_response :not_found

    other = User.create!(email_address: "late-buyer@example.com", password: "password", birth_date: "1990-01-01",
                         training_started_on: "2015-01-01", email_verified_at: Time.current)
    login(other)
    post "/api/my/demo_orders", params: { demo_order: { program_id: @program.id, payment_method: "card" } }, headers: HEADERS, as: :json
    assert_response :not_found
    post "/api/my/favorites", params: { program_id: @program.id }, headers: HEADERS, as: :json
    assert_response :not_found

    login(@buyer)
    get "/api/my/purchases/#{access.id}"
    assert response.parsed_body["purchase"]["viewable"]
    assert_equal "スクワット", response.parsed_body["purchase"]["content"]["days"].first["exercises"].first["name"]
    post "/api/my/training_logs", headers: HEADERS, as: :json,
         params: { training_log: { program_access_id: access.id, trained_on: Date.current.iso8601,
                                   exercises: [ { key: "d1e1", sets: [ { weight: 100, reps: 5 } ] } ] } }
    assert_response :created
  end

  # ---- S6: 販売再開 ----
  test "S6: resuming puts it back in search with the same content; the seller conditions are checked again" do
    start_sale!
    first_published_at = @program.reload.published_at
    post "#{sale_path}/suspend", headers: HEADERS

    @seller.update_columns(identity_verified_demo_at: nil)
    post "#{sale_path}/resume", headers: HEADERS
    assert_response :unprocessable_content
    assert_equal [ "identity_verified" ], failed_keys
    assert @program.reload.suspended?

    @seller.update_columns(identity_verified_demo_at: Time.current)
    travel 1.day
    login(@seller)
    post "#{sale_path}/resume", headers: HEADERS
    assert_response :ok
    @program.reload
    assert @program.published?
    assert_equal first_published_at, @program.published_at, "published_at is kept on resume (assumption)"
    assert_includes Program.search({}), @program
  end

  test "invalid transitions are refused with 409" do
    verify_identity!(@seller)
    login(@seller)
    [ "suspend", "resume", "return_to_draft" ].each do |action|
      post "#{sale_path}/#{action}", headers: HEADERS
      assert_response :conflict, "draft → #{action}"
    end
    post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :ok
    post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :conflict, "published → start again"
    post "#{sale_path}/resume", headers: HEADERS
    assert_response :conflict, "published → resume"
    post "#{sale_path}/suspend", headers: HEADERS
    post "#{sale_path}/suspend", headers: HEADERS
    assert_response :conflict, "suspended → suspend again"
    assert @program.reload.suspended?
  end

  test "other users cannot operate on the program" do
    start_sale!
    login(@buyer)
    %w[suspend resume return_to_draft].each do |action|
      post "#{sale_path}/#{action}", headers: HEADERS
      assert_response :not_found
    end
    get sale_path
    assert_response :not_found
    assert @program.reload.published?
  end

  private
    def sale_path = "/api/my/programs/#{@program.id}/sale"

    def failed_keys
      response.parsed_body["checks"].reject { |c| c["met"] }.map { |c| c["key"] }
    end

    def assert_refused_start(keys)
      post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
      assert_response :unprocessable_content
      assert_equal keys, failed_keys
      assert @program.reload.draft?
    end

    def start_sale!
      verify_identity!(@seller)
      login(@seller)
      post sale_path, params: { agreed: true }, headers: HEADERS, as: :json
      assert_response :ok
    end

    def verify_identity!(user)
      user.update!(identity_verified_demo_at: Time.current)
    end

    def complete_program(user)
      user.programs.create!(
        title: "脚の日", description: "内容", target_audience: "中級者", equipment: "バーベル", category: "power",
        duration_value: 4, duration_unit: "week", split_method: "上下分割", price: 3000,
        days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5, reps: "5") ]) ]
      )
    end

    def with_demo_disabled
      original = DemoProgramAccess.method(:enabled_environment?)
      DemoProgramAccess.define_singleton_method(:enabled_environment?) { false }
      yield
    ensure
      DemoProgramAccess.define_singleton_method(:enabled_environment?, original)
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end
end
