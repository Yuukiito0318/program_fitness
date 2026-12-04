require "test_helper"

# 退会機能の残りの点（2026-12-04 の決定 F1-F7）: report snapshots and favorites at erasure, no email to withdrawn
# users, the completion email, how operators see withdrawn users, and no user reports against withdrawn users.
class WithdrawalFollowupsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  ADMIN_PASSWORD = "admin-password-123"
  START = Time.zone.local(2026, 12, 4, 10, 0, 0)

  setup do
    travel_to START
    @buyer = users(:one)
    @buyer.update!(nickname: "購入者B", bio: "購入者の自己紹介", email_verified_at: Time.current)
    @seller = User.create!(email_address: "seller-f@example.com", password: "password", birth_date: "1990-01-01",
                           training_started_on: "2015-01-01", nickname: "販売者F", bio: "販売者の自己紹介",
                           email_verified_at: Time.current)
    @third = User.create!(email_address: "third-f@example.com", password: "password", birth_date: "1990-01-01",
                          training_started_on: "2015-01-01", nickname: "第三者F", email_verified_at: Time.current)
    @program = @seller.programs.create!(
      title: "脚の日", status: :published, published_at: Time.current, price: 3000,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット", sets: 5) ]) ]
    )
    @admin = AdminUser.create!(email_address: "f-admin@example.com", name: "運営F", password: ADMIN_PASSWORD,
                               user_management_access: true, inquiry_management_access: true, personal_info_access: true,
                               refund_view_access: true)
  end

  # ---- F1: report snapshots ----
  test "F1: erasure removes the profile from reports the user made or was the subject of; the content stays" do
    review = Review.create!(demo_program_access: DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago),
                            program: @program, user: @buyer, rating: 2, body: "微妙でした")
    about_user = report!(@third, @buyer, "user", { "nickname" => "購入者B", "bio" => "購入者の自己紹介", "clue" => "レビュー（No.#{review.id}）の投稿者" })
    about_review = report!(@third, @buyer, "review", { "rating" => 2, "body" => "微妙でした", "author_nickname" => "購入者B",
                                                       "program_title" => "脚の日", "edited" => false }, review: review)
    about_program = report!(@buyer, @seller, "program", { "title" => "脚の日", "seller_nickname" => "販売者F", "description" => "内容" },
                            program: @program)
    by_buyer = report!(@buyer, @third, "user", { "nickname" => "第三者F", "bio" => nil, "clue" => "手がかり" })

    UserWithdrawal.new(@buyer).call!(kind: "self")
    travel 1.year - 1.minute
    WithdrawnUserPurge.run
    assert_equal "購入者B", about_user.reload.snapshot["nickname"], "unchanged during the retention period"

    travel 2.minutes
    WithdrawnUserPurge.run
    assert_equal({ "nickname" => "退会したユーザー（個人情報削除済み）", "bio" => nil, "clue" => "レビュー（No.#{review.id}）の投稿者" },
                 about_user.reload.snapshot)
    snapshot = about_review.reload.snapshot
    assert_equal "退会したユーザー（個人情報削除済み）", snapshot["author_nickname"]
    assert_equal [ 2, "微妙でした", "脚の日" ], snapshot.values_at("rating", "body", "program_title"), "the content stays"
    assert_equal "販売者F", about_program.reload.snapshot["seller_nickname"], "someone else's profile is not touched"
    assert_equal "第三者F", by_buyer.reload.snapshot["nickname"], "the report the buyer made keeps its (other) target"
    assert_equal [ "harassment", "詳細" ], [ by_buyer.reason_category, by_buyer.detail ]

    login_admin
    get "/api/admin/reports/#{by_buyer.id}"
    assert_equal "退会したユーザー（個人情報削除済み）", response.parsed_body["report"]["reporter"]["nickname"]
    get "/api/admin/reports/#{about_user.id}"
    assert_match "退会したユーザー（個人情報削除済み）", response.parsed_body["report"]["target_label"]
    assert_not_includes response.body, "購入者の自己紹介"
  end

  # ---- F2: no email to withdrawn users ----
  test "F2: inquiry replies to a withdrawn user are saved but not emailed; others still get them" do
    withdrawn_inquiry = Inquiry.submit!(user: @buyer, category: "purchase", subject: "質問B", body: "本文")
    other_inquiry = Inquiry.submit!(user: @third, category: "purchase", subject: "質問T", body: "本文")
    UserWithdrawal.new(@buyer).call!(kind: "self")
    login_admin

    perform_enqueued_jobs do
      post "/api/admin/inquiries/#{withdrawn_inquiry.id}/replies", params: { body: "回答します" }, headers: HEADERS, as: :json
      assert_response :created
      post "/api/admin/inquiries/#{other_inquiry.id}/replies", params: { body: "回答します" }, headers: HEADERS, as: :json
      assert_response :created
      patch "/api/admin/inquiries/#{withdrawn_inquiry.id}", params: { expected_reply_on: "2026-12-10" }, headers: HEADERS, as: :json
    end
    assert_equal 2, withdrawn_inquiry.reload.messages.count, "the reply is saved"
    recipients = ActionMailer::Base.deliveries.flat_map(&:to)
    assert_not_includes recipients, @buyer.email_address
    assert_includes recipients, @third.email_address
  end

  test "F2: program suspension notices and guest acknowledgements are not sent to a withdrawn user" do
    UserWithdrawal.new(@seller).call!(kind: "self") # the program on sale is suspended (W4)
    login_admin
    perform_enqueued_jobs do
      post "/api/admin/programs/#{@program.id}/suspension", params: { reason: "確認のため" }, headers: HEADERS, as: :json
      assert_response :created
      delete "/api/admin/programs/#{@program.id}/suspension", params: { reason: "確認済み" }, headers: HEADERS, as: :json
      assert_response :ok
      post "/api/contact", params: { contact: { contact_email: @seller.email_address, contact_name: "販売者", category: "account",
                                                subject: "ログインできない", body: "本文" } }, headers: HEADERS, as: :json
      assert_response :created
    end
    assert @program.reload.suspended?, "the operator actions still work"
    assert_empty ActionMailer::Base.deliveries.select { |m| m.to.include?(@seller.email_address) }
  end

  test "F2: the check is in the mailer itself, so every mailer skips withdrawn addresses except the withdrawal notices" do
    UserWithdrawal.new(@buyer).call!(kind: "self")
    assert_not AccountMailer.account_reinstated(@buyer).message.perform_deliveries
    assert_not InquiryMailer.received(Inquiry.submit!(user: @buyer, category: "other", subject: "s", body: "b")).message.perform_deliveries
    assert AccountMailer.account_withdrawn(@buyer, @buyer.email_address).message.perform_deliveries
    assert AccountMailer.account_withdrawn_by_admin(@buyer, "理由", @buyer.email_address).message.perform_deliveries
    assert AccountMailer.account_reinstated(@third).message.perform_deliveries, "not withdrawn: sent as before"
  end

  # ---- F3: completion email ----
  test "F3: the user's own withdrawal sends a completion email with the date, the retention period and a contact" do
    login(@buyer)
    perform_enqueued_jobs do
      post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
    end
    assert_response :ok
    mail = ActionMailer::Base.deliveries.find { |m| m.subject.include?("退会手続きが完了しました") }
    assert mail, "the completion email was sent"
    assert_equal [ "one@example.com" ], mail.to
    text = mail.text_part.body.to_s
    assert_match "2026年12月4日 10:00", text
    assert_match "退会から1年保存した後に削除します", text
    assert_match "お心当たりがない場合", text
  end

  test "F3: a mail failure does not undo the withdrawal" do
    login(@buyer)
    original = AccountMailer.method(:account_withdrawn)
    AccountMailer.define_singleton_method(:account_withdrawn) { |*| raise "SMTP down" }
    begin
      post "/api/my/withdrawal", params: { password: "password" }, headers: HEADERS, as: :json
    ensure
      AccountMailer.singleton_class.send(:remove_method, :account_withdrawn)
      AccountMailer.define_singleton_method(:account_withdrawn, original) unless AccountMailer.respond_to?(:account_withdrawn)
    end
    assert_response :ok
    assert @buyer.reload.withdrawn?
  end

  # ---- F4: favorites ----
  test "F4: favorites are deleted at erasure, not during the retention period" do
    Favorite.create!(user: @buyer, program: @program)
    UserWithdrawal.new(@buyer).call!(kind: "self")
    travel 1.year - 1.minute
    WithdrawnUserPurge.run
    assert_equal 1, @buyer.favorites.count
    travel 2.minutes
    WithdrawnUserPurge.run
    assert_equal 0, @buyer.favorites.count
    assert Program.exists?(@program.id)
  end

  # ---- F5: how operators see withdrawn users ----
  test "F5: operator lists and details show withdrawn and erased users as such" do
    access = DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago)
    Review.create!(demo_program_access: access, program: @program, user: @buyer, rating: 4, body: "良い")
    UserWithdrawal.new(@seller).call!(kind: "self")
    travel 1.day
    UserWithdrawal.new(@buyer).call!(kind: "self")
    travel 1.year - 12.hours # the seller is past the retention period, the buyer is not
    WithdrawnUserPurge.run
    login_admin

    get "/api/admin/orders/#{access.id}"
    order = response.parsed_body["order"]
    assert_equal({ "id" => @buyer.id, "nickname" => "購入者B（退会済み）", "withdrawn" => true, "personal_data_erased" => false,
                   "email_address" => "one@example.com" }, order["buyer"])
    assert_equal({ "id" => @seller.id, "nickname" => "退会したユーザー（個人情報削除済み）", "withdrawn" => true,
                   "personal_data_erased" => true, "email_address" => nil }, order["seller"])
    get "/api/admin/orders"
    assert_equal "退会したユーザー（個人情報削除済み）", response.parsed_body["orders"].first["seller"]["nickname"]
    get "/api/admin/reviews"
    assert_equal "購入者B（退会済み）", response.parsed_body["reviews"].first["author"]["nickname"]
    get "/api/admin/programs"
    assert_equal "退会したユーザー（個人情報削除済み）", response.parsed_body["programs"].first["seller"]["nickname"]
    get "/api/admin/users", params: { status: "withdrawn" }
    names = response.parsed_body["users"].to_h { |u| [ u["id"], u["nickname"] ] }
    assert_equal({ @seller.id => "退会したユーザー（個人情報削除済み）", @buyer.id => "購入者B" }, names)
  end

  # ---- F6: reports against withdrawn users ----
  test "F6: a withdrawn author cannot be reported as a user; the review itself can" do
    review = Review.create!(demo_program_access: DemoProgramAccess.grant!(user: @buyer, program: @program, purchased_at: 11.days.ago),
                            program: @program, user: @buyer, rating: 1, body: "ひどい")
    UserWithdrawal.new(@buyer).call!(kind: "self")
    login(@third)
    post "/api/my/reports", params: { report: { target_kind: "user", context: "review_author", review_id: review.id,
                                                reason_category: "harassment", detail: "暴言" } }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal "このユーザーは退会しているため、ユーザーとしては通報できません。レビューやプログラムへの通報はできます。",
                 response.parsed_body["error"]
    post "/api/my/reports", params: { report: { target_kind: "review", review_id: review.id, reason_category: "harassment",
                                                detail: "暴言" } }, headers: HEADERS, as: :json
    assert_response :created
  end

  private
    def report!(reporter, reported, kind, snapshot, **attrs)
      Report.create!(reporter: reporter, reported_user: reported, target_kind: kind,
                     target_key: "#{kind}:#{SecureRandom.hex(4)}", reason_category: "harassment", detail: "詳細",
                     snapshot: snapshot, status: "open", **attrs)
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin
      post "/api/admin/session", params: { email_address: @admin.email_address, password: ADMIN_PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
