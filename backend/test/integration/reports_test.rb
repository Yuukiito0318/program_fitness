require "test_helper"

# Reports (通報) by users and operator report management (decisions R1-R8).
class ReportsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    travel_to Time.zone.local(2026, 12, 1, 10, 0, 0)
    @seller = users(:two)
    @seller.update!(nickname: "販売花子")
    @reporter = users(:one)
    @reporter.update!(nickname: "通報者R")
    @author = User.create!(email_address: "author-r@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "投稿者A")
    @program = @seller.programs.create!(title: "脚の日", description: "内容", status: :published, published_at: Time.current, price: 3000)
    author_access = DemoProgramAccess.grant!(user: @author, program: @program, purchased_at: 11.days.ago)
    @review = Review.create!(demo_program_access: author_access, program: @program, user: @author, rating: 1, body: "ひどいレビュー本文")
    @admin = AdminUser.create!(email_address: "reports-admin@example.com", name: "運営R", password: PASSWORD)
    @admin_pi = AdminUser.create!(email_address: "reports-pi@example.com", name: "運営PI", password: PASSWORD, personal_info_access: true)
  end

  # ---- R1 ----
  test "R1: login required; one's own program, review or self cannot be reported" do
    post_report(target_kind: "program", program_id: @program.id)
    assert_response :unauthorized

    login(@seller)
    post_report(target_kind: "program", program_id: @program.id)
    assert_response :forbidden
    post_report(target_kind: "user", context: "program_seller", program_id: @program.id)
    assert_response :forbidden

    login(@author)
    post_report(target_kind: "review", review_id: @review.id)
    assert_response :forbidden
    post_report(target_kind: "user", context: "review_author", review_id: @review.id)
    assert_response :forbidden
    assert_equal 0, Report.count
  end

  # ---- R2 ----
  test "R2: programs on sale or bought and viewable; not drafts or unbought suspended ones; only shown reviews" do
    login(@reporter)
    post_report(target_kind: "program", program_id: @program.id)
    assert_response :created

    suspended = @seller.programs.create!(title: "停止中", status: :suspended, published_at: 1.day.ago, price: 500)
    post_report(target_kind: "program", program_id: suspended.id)
    assert_response :not_found, "not on sale and not bought"
    DemoProgramAccess.grant!(user: @reporter, program: suspended)
    post_report(target_kind: "program", program_id: suspended.id, reason_category: "copyright", source_url: "https://example.com/copy")
    assert_response :created, "bought and viewable (e.g. from the purchased view)"

    draft = @seller.programs.create!(title: "下書き", price: 500)
    post_report(target_kind: "program", program_id: draft.id)
    assert_response :not_found
    admin_suspended = @seller.programs.create!(title: "運営停止", status: :admin_suspended, published_at: 1.day.ago, price: 500)
    post_report(target_kind: "program", program_id: admin_suspended.id)
    assert_response :not_found

    post_report(target_kind: "review", review_id: @review.id)
    assert_response :created
    hidden = Review.create!(demo_program_access: DemoProgramAccess.grant!(user: @author, program: suspended),
                            program: suspended, user: @author, rating: 2, body: "削除済み", deleted_by_author_at: Time.current)
    post_report(target_kind: "review", review_id: hidden.id)
    assert_response :not_found, "a review deleted by its author is not shown"
    post_report(target_kind: "user", context: "review_author", review_id: hidden.id)
    assert_response :not_found
  end

  # ---- R3 ----
  test "R3: category and detail are required, detail up to 1000 chars, URL only for copyright and http(s)" do
    login(@reporter)
    post_report(target_kind: "program", program_id: @program.id, reason_category: "", detail: "")
    assert_response :unprocessable_content
    assert_equal %w[detail reason_category], response.parsed_body["errors"].keys.sort
    post_report(target_kind: "program", program_id: @program.id, reason_category: "nope")
    assert response.parsed_body["errors"].key?("reason_category")
    post_report(target_kind: "program", program_id: @program.id, detail: "あ" * 1001)
    assert response.parsed_body["errors"].key?("detail")
    post_report(target_kind: "program", program_id: @program.id, reason_category: "inappropriate", source_url: "https://example.com")
    assert_match "無断転載", response.parsed_body["errors"]["source_url"].first
    post_report(target_kind: "program", program_id: @program.id, reason_category: "copyright", source_url: "javascript:alert(1)")
    assert response.parsed_body["errors"].key?("source_url")
    post_report(target_kind: "program", program_id: @program.id, reason_category: "copyright", source_url: "ftp://example.com/x")
    assert response.parsed_body["errors"].key?("source_url")
    assert_equal 0, Report.count

    post_report(target_kind: "program", program_id: @program.id, reason_category: "copyright", detail: "あ" * 1000,
                source_url: "https://example.com/stolen")
    assert_response :created
    assert_equal "https://example.com/stolen", Report.sole.source_url
  end

  # ---- R4 ----
  test "R4: one open / in-progress report per reporter and target (also in the DB); allowed again after closing" do
    login(@reporter)
    post_report(target_kind: "user", context: "program_seller", program_id: @program.id)
    assert_response :created
    # The same user reached through another clue (a review they wrote) is the same target
    author_program = @author.programs.create!(title: "投稿者のプログラム", status: :published, published_at: Time.current, price: 500)
    seller_review = Review.create!(demo_program_access: DemoProgramAccess.grant!(user: @seller, program: author_program),
                                   program: author_program, user: @seller, rating: 4, body: "販売者のレビュー")
    post_report(target_kind: "user", context: "review_author", review_id: seller_review.id)
    assert_response :conflict
    assert_equal "この内容はすでに通報済みで、運営が確認しています。", response.parsed_body["error"]

    report = Report.sole
    assert_raises(ActiveRecord::RecordNotUnique) do
      Report.create!(reporter: @reporter, target_kind: "user", target_key: report.target_key, reported_user: @seller,
                     reason_category: "spam", detail: "DB")
    end

    report.change_status!(admin: @admin, to: "in_progress", note: nil)
    post_report(target_kind: "user", context: "program_seller", program_id: @program.id)
    assert_response :conflict
    report.change_status!(admin: @admin, to: "no_action", note: "問題なし")
    post_report(target_kind: "user", context: "program_seller", program_id: @program.id)
    assert_response :created
  end

  # ---- R5 ----
  test "R5: the reported user is decided from the clue; public APIs expose no user id or email" do
    login(@reporter)
    post_report(target_kind: "user", context: "program_seller", program_id: @program.id)
    assert_equal @seller.id, Report.last.reported_user_id
    post_report(target_kind: "user", context: "review_author", review_id: @review.id)
    assert_equal @author.id, Report.last.reported_user_id
    post_report(target_kind: "review", review_id: @review.id)
    assert_equal [ @author.id, @review.id ], Report.last.values_at(:reported_user_id, :review_id)

    get "/api/programs/#{@program.id}"
    assert_not response.parsed_body["program"]["creator"].key?("id")
    assert_not_includes response.body, @seller.email_address
    get "/api/programs/#{@program.id}/reviews"
    assert_not response.parsed_body["reviews"].first.key?("user_id")
    assert_not_includes response.body, @author.email_address
  end

  # ---- R6 ----
  test "R6: transitions, required notes, invalid / repeated changes refused, history recorded" do
    report = create_report!
    login_admin(@admin)
    patch admin_path(report), params: { status: "resolved", note: "x" }, headers: HEADERS, as: :json
    assert_response :conflict, "open → resolved directly is not allowed"
    patch admin_path(report), params: { status: "in_progress" }, headers: HEADERS, as: :json
    assert_response :ok
    patch admin_path(report), params: { status: "in_progress" }, headers: HEADERS, as: :json
    assert_response :conflict, "repeated change"
    patch admin_path(report), params: { status: "resolved", note: " " }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("note")
    patch admin_path(report), params: { status: "resolved", note: "レビュー管理で削除した" }, headers: HEADERS, as: :json
    assert_response :ok
    %w[open in_progress no_action].each do |to|
      patch admin_path(report), params: { status: to, note: "戻す" }, headers: HEADERS, as: :json
      assert_response :conflict, "resolved → #{to}"
    end
    assert_equal [ %w[open in_progress], %w[in_progress resolved] ], report.reload.events.map { |e| [ e.from_status, e.to_status ] }
    assert_equal [ nil, "レビュー管理で削除した" ], report.events.map(&:note)
    assert_equal [ @admin.id ] * 2, report.events.map(&:admin_user_id)
    assert_equal 2, AdminAuditLog.where(action: "update_report", target: report).count
  end

  # ---- R7 ----
  test "R7: the reporter sees only the status label, never notes or the outcome; others' reports are not visible" do
    report = create_report!
    report.change_status!(admin: @admin, to: "in_progress", note: "内部メモ1")
    report.change_status!(admin: @admin, to: "resolved", note: "削除しました（内部）")

    login(@reporter)
    get "/api/my/reports"
    row = response.parsed_body["reports"].sole
    assert_equal "対応を終えました", row["status_label"]
    assert_not row.key?("status")
    assert_not_includes response.body, "内部"
    assert_not_includes response.body, "resolved"

    login(@author)
    get "/api/my/reports"
    assert_empty response.parsed_body["reports"]
  end

  # ---- R8 ----
  test "R8: enabled operators only; personal information only with personal_info_access" do
    report = create_report!
    get "/api/admin/reports"
    assert_response :unauthorized
    login(@reporter)
    get "/api/admin/reports"
    assert_response :unauthorized

    login_admin(@admin)
    get admin_path(report)
    assert_response :ok
    assert_nil response.parsed_body["report"]["reporter"]["email_address"]
    assert_not_includes response.body, @reporter.email_address
    assert_not_includes response.body, @seller.email_address
    assert_equal({ "personal_info" => false }, AdminAuditLog.where(action: "view_report").last.metadata)
    get "/api/admin/reports", params: { reporter: @reporter.email_address }
    assert_empty response.parsed_body["reports"]

    login_admin(@admin_pi)
    get admin_path(report)
    assert_equal @reporter.email_address, response.parsed_body["report"]["reporter"]["email_address"]
    assert_equal @seller.email_address, response.parsed_body["report"]["reported_user"]["email_address"]

    login_admin(@admin)
    @admin.update!(disabled_at: Time.current)
    patch admin_path(report), params: { status: "in_progress" }, headers: HEADERS, as: :json
    assert_response :unauthorized
    assert report.reload.open?
  end

  test "the report-time snapshot remains after the target changes; reporting changes no target; filters and counts" do
    login(@reporter)
    post_report(target_kind: "review", review_id: @review.id, reason_category: "harassment")
    review_report = Report.last
    post_report(target_kind: "program", program_id: @program.id)
    program_report = Report.last
    assert_equal "visible", @review.reload.status
    assert @program.reload.published?
    assert_not @author.reload.suspended?

    @review.edit!(rating: 5, body: "書き換えた本文")
    @review.remove_by_admin!(admin: @admin, reason: "違反")
    @program.update_columns(title: "改名後")

    login_admin(@admin)
    get admin_path(review_report)
    body = response.parsed_body["report"]
    assert_equal [ 1, "ひどいレビュー本文", "投稿者A" ], body["snapshot"].values_at("rating", "body", "author_nickname")
    assert_equal "運営が削除", body["current_state"]["label"]
    get admin_path(program_report)
    assert_equal "脚の日", response.parsed_body["report"]["snapshot"]["title"]
    assert_equal "販売中", response.parsed_body["report"]["current_state"]["label"]

    # Another reporter on the same program
    other = User.create!(email_address: "other-r@example.com", password: "password", birth_date: "1990-01-01", training_started_on: "2015-01-01", nickname: "別の人")
    login(other)
    post_report(target_kind: "program", program_id: @program.id, reason_category: "spam")
    login_admin(@admin)
    get admin_path(program_report)
    assert_equal({ "total" => 1, "active" => 1 }, response.parsed_body["report"]["other_reports"])

    {
      { status: "open" } => 3, { target_kind: "review" } => 1, { reason_category: "spam" } => 1,
      { reporter: "##{@reporter.id}" } => 2, { reported: "販売" } => 2, { reported_user_id: @author.id } => 1,
      { created_from: Date.current.iso8601 } => 3, { created_to: (Date.current - 1).iso8601 } => 0
    }.each do |filter, count|
      get "/api/admin/reports", params: filter
      assert_equal count, response.parsed_body["total"], filter.inspect
    end

    get "/api/admin/dashboard"
    assert_equal({ "open" => 3, "in_progress" => 0 }, response.parsed_body["reports"])
    get "/api/admin/users/#{@seller.id}"
    assert_equal({ "about_user" => { "total" => 0, "open" => 0 }, "about_programs" => { "total" => 2, "open" => 2 },
                   "about_reviews" => { "total" => 0, "open" => 0 }, "submitted" => 0 }, response.parsed_body["user"]["reports"])
    get "/api/admin/users/#{@reporter.id}"
    assert_equal 2, response.parsed_body["user"]["reports"]["submitted"]
  end

  private
    def admin_path(report) = "/api/admin/reports/#{report.id}"

    def post_report(target_kind:, program_id: nil, review_id: nil, context: nil, reason_category: "inappropriate",
                    detail: "不適切です", source_url: nil)
      post "/api/my/reports", headers: HEADERS, as: :json, params: { report: {
        target_kind: target_kind, program_id: program_id, review_id: review_id, context: context,
        reason_category: reason_category, detail: detail, source_url: source_url
      }.compact }
    end

    def create_report!
      Report.build_for(@reporter, { target_kind: "program", program_id: @program.id })
            .tap { |r| r.assign_attributes(reason_category: "inappropriate", detail: "不適切") }.tap(&:save!)
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
