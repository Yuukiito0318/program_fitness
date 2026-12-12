require "test_helper"

# 4-1 CSV出力：権限（CSV出力）、個人情報の列（個人情報の閲覧の権限もあるときだけ）、今の絞り込みの条件のまま、
# 文字コード（UTF-8・BOM 付き・数式の無害化）、操作履歴、件数の上限（仮定：10,000件）。
class AdminCsvExportsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"
  BOM = "﻿"

  setup do
    @buyer = users(:one)
    @buyer.update!(nickname: "=購入太郎") # starts with "=": must not become an Excel formula
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    program = @seller.programs.create!(title: "脚の日", price: 3000, status: :published, published_at: Time.current)
    @order = DemoProgramAccess.grant!(user: @buyer, program: program)
    @full = AdminUser.create!(email_address: "csv@example.com", name: "CSV担当", password: PASSWORD, csv_export_access: true,
                              personal_info_access: true, refund_view_access: true, inquiry_management_access: true)
    @no_personal = AdminUser.create!(email_address: "csv2@example.com", name: "CSV担当（個人情報なし）", password: PASSWORD,
                                     csv_export_access: true)
    @none = AdminUser.create!(email_address: "none@example.com", name: "権限なし", password: PASSWORD, personal_info_access: true)
  end

  LISTS = %w[users programs orders refund_requests reviews reports inquiries sales].freeze

  test "only operators with the CSV permission can export, from every list" do
    admin_login(@none)
    LISTS.each do |list|
      get "/api/admin/#{list}/export", headers: HEADERS
      assert_response :forbidden, list
    end
    assert_equal 0, AdminAuditLog.where(action: "export_csv").count

    admin_login(@full)
    LISTS.each do |list|
      get "/api/admin/#{list}/export", headers: HEADERS
      assert_response :success, list
      assert_match %r{\Atext/csv}, response.media_type, list
      assert response.body.dup.force_encoding("UTF-8").start_with?(BOM), "#{list}: UTF-8 with a BOM"
      assert_match(/attachment; filename="#{list}-\d{8}-\d{6}\.csv"/, response.headers["Content-Disposition"])
    end
    assert_equal LISTS.size, AdminAuditLog.where(action: "export_csv").count
  end

  test "the CSV keeps the permissions of the list itself (refunds, inquiries)" do
    admin_login(@no_personal) # CSV permission but no refund-view / inquiry permission
    get "/api/admin/refund_requests/export", headers: HEADERS
    assert_response :forbidden
    get "/api/admin/inquiries/export", headers: HEADERS
    assert_response :forbidden
  end

  test "personal columns only with the personal information permission too" do
    admin_login(@full)
    rows = csv("/api/admin/orders/export")
    assert_includes rows.first, "購入者のメールアドレス"
    assert_includes rows[1], @buyer.email_address
    log = AdminAuditLog.where(action: "export_csv").last
    assert_equal true, log.metadata["personal_info"]

    admin_login(@no_personal)
    rows = csv("/api/admin/orders/export")
    assert_not rows.first.any? { |h| h.include?("メールアドレス") }
    assert_not rows.flatten.any? { |v| v.include?("@example.com") }
    rows = csv("/api/admin/users/export")
    assert_not rows.first.include?("生年月日")
    assert_equal false, AdminAuditLog.where(action: "export_csv").last.metadata["personal_info"]
  end

  test "the current search conditions are used and recorded with the number of rows" do
    other = @buyer.programs.create!(title: "腕の日", price: 500, status: :published, published_at: Time.current)
    DemoProgramAccess.grant!(user: @seller, program: other)
    admin_login(@full)

    rows = csv("/api/admin/orders/export?program=%E8%85%95") # 腕
    assert_equal 2, rows.size, "header + 1 row"
    assert_equal "腕の日", rows[1][2]
    log = AdminAuditLog.where(action: "export_csv").last
    assert_equal({ "program" => "腕" }, log.metadata["conditions"])
    assert_equal "orders", log.metadata["list"]
    assert_equal "購入・販売履歴", log.metadata["list_label"]
    assert_equal 1, log.metadata["count"]
    assert_equal @full.id, log.admin_user_id

    rows = csv("/api/admin/sales/export?payout_status=unpaid")
    assert_equal [ "3000", "240", "2760", "未確定", "未払い" ], rows.find { |r| r[0] == @order.order_number }.values_at(7, 8, 9, 10, 11)
  end

  test "values that Excel would run as a formula are neutralized" do
    admin_login(@full)
    rows = csv("/api/admin/users/export?q=%3D") # "="
    assert_equal "'=購入太郎", rows[1][1]
  end

  test "above the limit nothing is exported (assumption) and nothing is recorded" do
    admin_login(@full)
    stub_const(AdminCsvExport, :MAX_ROWS, 1) do
      get "/api/admin/users/export", headers: HEADERS
    end
    assert_response :unprocessable_content
    assert_match "上限", response.parsed_body["error"]
    assert_equal 0, AdminAuditLog.where(action: "export_csv").count
  end

  test "the CSV permission is in the single list of permissions" do
    assert_equal "CSV出力", AdminUser::PERMISSIONS["csv_export_access"][:label]
  end

  private
    def csv(path)
      get path, headers: HEADERS
      assert_response :success
      text = response.body.dup.force_encoding("UTF-8").delete_prefix(BOM)
      text.split("\r\n").map { |line| parse_line(line) }
    end

    # Enough for these checks (no newlines inside fields here)
    def parse_line(line)
      line.scan(/(?:"((?:[^"]|"")*)"|([^,]*))(?:,|\z)/).map { |q, plain| q ? q.gsub('""', '"') : plain }[0...-1]
    end

    def stub_const(mod, name, value)
      old = mod.const_get(name)
      mod.send(:remove_const, name)
      mod.const_set(name, value)
      yield
    ensure
      mod.send(:remove_const, name)
      mod.const_set(name, old)
    end

    def admin_login(admin)
      delete "/api/admin/session", headers: HEADERS
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
