require "test_helper"

# Operator search by user ID ("#12") in user management and the order history, and the identity verification
# (demo) status in the operator user detail.
class AdminSearchAndIdentityTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    @buyer = users(:one)
    @buyer.update!(nickname: "購入太郎")
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    program = @seller.programs.create!(title: "脚の日", status: :published, published_at: Time.current, price: 3000)
    @order = DemoProgramAccess.grant!(user: @buyer, program: program)
    @viewer = AdminUser.create!(email_address: "search-viewer@example.com", name: "閲覧", password: PASSWORD)
    @pi = AdminUser.create!(email_address: "search-pi@example.com", name: "個人情報可", password: PASSWORD, personal_info_access: true)
  end

  test "user management: #ID and plain ID search; nickname search unchanged; email search still needs the permission" do
    login_admin(@viewer)
    [ "##{@buyer.id}", @buyer.id.to_s ].each do |q|
      get "/api/admin/users", params: { q: q }
      assert_equal [ @buyer.id ], response.parsed_body["users"].map { |u| u["id"] }, q
    end
    get "/api/admin/users", params: { q: "花子" }
    assert_equal [ @seller.id ], response.parsed_body["users"].map { |u| u["id"] }
    get "/api/admin/users", params: { q: @buyer.email_address }
    assert_empty response.parsed_body["users"], "no email search without personal_info_access"
    get "/api/admin/users", params: { q: "##{@buyer.id}" }
    assert_not_includes response.body, @buyer.email_address, "an ID search does not reveal the email"

    login_admin(@pi)
    get "/api/admin/users", params: { q: @buyer.email_address }
    assert_equal [ @buyer.id ], response.parsed_body["users"].map { |u| u["id"] }
    get "/api/admin/users", params: { q: "##{@seller.id}" }
    assert_equal [ @seller.id ], response.parsed_body["users"].map { |u| u["id"] }
  end

  test "order history: buyer / seller #ID search; email search still needs the permission" do
    login_admin(@viewer)
    { { buyer: "##{@buyer.id}" } => [ @order.id ], { buyer: @buyer.id.to_s } => [ @order.id ],
      { seller: "##{@seller.id}" } => [ @order.id ], { buyer: "##{@seller.id}" } => [],
      { buyer: @buyer.email_address } => [], { buyer: "購入" } => [ @order.id ] }.each do |filter, ids|
      get "/api/admin/orders", params: filter
      assert_equal ids, response.parsed_body["orders"].map { |o| o["id"] }, filter.inspect
    end
    login_admin(@pi)
    get "/api/admin/orders", params: { buyer: @buyer.email_address }
    assert_equal [ @order.id ], response.parsed_body["orders"].map { |o| o["id"] }
  end

  test "user detail returns the identity verification (demo) status; not_available outside development / test" do
    login_admin(@viewer)
    get "/api/admin/users/#{@buyer.id}"
    assert_equal({ "status" => "unverified", "verified_at" => nil, "demo_available" => true },
                 response.parsed_body["user"]["seller_requirements"]["identity_verification"])

    verified_at = Time.zone.local(2026, 12, 1, 9, 0, 0)
    @buyer.update!(identity_verified_demo_at: verified_at)
    get "/api/admin/users/#{@buyer.id}"
    iv = response.parsed_body["user"]["seller_requirements"]["identity_verification"]
    assert_equal [ "verified_demo", verified_at.iso8601 ], iv.values_at("status", "verified_at")

    with_demo_disabled do
      get "/api/admin/users/#{@buyer.id}"
      iv = response.parsed_body["user"]["seller_requirements"]["identity_verification"]
      assert_equal({ "status" => "not_available", "verified_at" => nil, "demo_available" => false }, iv)
    end
  end

  private
    def with_demo_disabled
      original = DemoProgramAccess.method(:enabled_environment?)
      DemoProgramAccess.define_singleton_method(:enabled_environment?) { false }
      yield
    ensure
      DemoProgramAccess.define_singleton_method(:enabled_environment?, original)
    end

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
