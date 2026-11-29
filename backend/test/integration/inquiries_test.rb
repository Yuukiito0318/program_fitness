require "test_helper"

class InquiriesTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  # A delivery method that always fails, to simulate an SMTP outage.
  class FailingDelivery
    def initialize(_settings); end
    def deliver!(_mail) = raise(Net::SMTPServerBusy, "SMTP is down")
  end

  setup do
    @user = users(:one)
    @other = users(:two)
    @manager = AdminUser.create!(email_address: "inq-ops@example.com", name: "運営Q", password: PASSWORD,
                                 inquiry_management_access: true)
    @viewer = AdminUser.create!(email_address: "inq-viewer@example.com", name: "運営V", password: PASSWORD)
  end

  test "a logged-in user sends an inquiry and gets a confirmation email; body is kept as text" do
    post "/api/my/inquiries", params: { inquiry: { category: "program", subject: "質問", body: "x" } }, headers: HEADERS, as: :json
    assert_response :unauthorized

    login_user(@user)
    post "/api/my/inquiries", params: { inquiry: { category: "nope", subject: "", body: "" } }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal %w[body category subject], response.parsed_body["errors"].keys.sort

    assert_enqueued_emails 1 do
      post "/api/my/inquiries", headers: HEADERS, as: :json,
           params: { inquiry: { category: "bug", subject: "画面が崩れる", body: "<script>alert(1)</script>\n2行目" } }
    end
    assert_response :created
    inquiry = response.parsed_body["inquiry"]
    assert_equal "open", inquiry["status"]
    assert_equal "<script>alert(1)</script>\n2行目", inquiry["messages"].first["body"]

    mail = InquiryMailer.received(Inquiry.find(inquiry["id"])).deliver_now
    assert_includes mail.html_part.decoded, "&lt;script&gt;", "escaped in the HTML email"
    assert_equal [ "created" ], Inquiry.find(inquiry["id"]).events.pluck(:action)
  end

  test "users can only see their own inquiries" do
    mine = Inquiry.submit!(user: @user, category: "account", subject: "自分の", body: "本文")
    theirs = Inquiry.submit!(user: @other, category: "account", subject: "他人の", body: "他人の本文")

    login_user(@user)
    get "/api/my/inquiries"
    assert_equal [ mine.id ], response.parsed_body["inquiries"].map { |i| i["id"] }
    get "/api/my/inquiries/#{theirs.id}"
    assert_response :not_found
    assert_not_includes response.body, "他人の本文"
  end

  test "admin APIs need an operator login; viewing and changes need the inquiry permission" do
    inquiry = Inquiry.submit!(user: @user, category: "other", subject: "s", body: "秘密の本文")

    login_user(@user)
    get "/api/admin/inquiries"
    assert_response :unauthorized

    login_admin(@viewer)
    get "/api/admin/inquiries"
    assert_response :forbidden
    get "/api/admin/inquiries/#{inquiry.id}"
    assert_response :forbidden
    assert_not_includes response.body, "秘密の本文"
    get "/api/admin/operators"
    assert_response :forbidden
    get "/api/admin/dashboard"
    assert_nil response.parsed_body["inquiries"], "inquiry counts are hidden without the permission"
    post "/api/admin/inquiries/#{inquiry.id}/replies", params: { body: "返信" }, headers: HEADERS, as: :json
    assert_response :forbidden
    patch "/api/admin/inquiries/#{inquiry.id}", params: { status: "resolved" }, headers: HEADERS, as: :json
    assert_response :forbidden
    post "/api/admin/inquiries/#{inquiry.id}/notes", params: { body: "メモ" }, headers: HEADERS, as: :json
    assert_response :forbidden
    assert inquiry.reload.open?
    assert_equal 1, inquiry.messages.count
  end

  test "operator replies, changes status, assigns and adds a note; users never see the note" do
    inquiry = Inquiry.submit!(user: @user, category: "program", subject: "購入前の質問", body: "質問です")
    login_admin(@manager)

    patch "/api/admin/inquiries/#{inquiry.id}", headers: HEADERS, as: :json,
          params: { status: "in_progress", assigned_admin_id: @manager.id, expected_reply_on: "2026-12-01" }
    assert_response :ok
    post "/api/admin/inquiries/#{inquiry.id}/notes", params: { body: "販売者に確認中（内部）" }, headers: HEADERS, as: :json
    assert_response :created

    assert_enqueued_emails 1 do
      post "/api/admin/inquiries/#{inquiry.id}/replies", params: { body: "確認しました。回答です。", status: "resolved" },
                                                         headers: HEADERS, as: :json
    end
    assert_response :created
    reply = inquiry.reload.messages.last
    mail = InquiryMailer.replied(reply).deliver_now
    assert_includes mail.text_part.decoded, "確認しました。回答です。"
    assert_not_includes mail.text_part.decoded, "販売者に確認中"
    assert_not_includes mail.html_part.decoded, "販売者に確認中"

    assert_equal %w[created status_changed assigned expected_reply_set note_added replied status_changed],
                 inquiry.events.pluck(:action)
    assert_equal %w[admin_login update_inquiry add_inquiry_note reply_inquiry],
                 AdminAuditLog.where(admin_user: @manager).order(:id).pluck(:action)

    login_user(@user)
    get "/api/my/inquiries/#{inquiry.id}"
    body = response.parsed_body["inquiry"]
    assert_equal "resolved", body["status"]
    assert_equal %w[user admin], body["messages"].map { |m| m["from"] }
    assert_not_includes response.body, "販売者に確認中"
    assert_not_includes response.body, "運営Q", "operator names are not shown to users"
    assert_nil body["notes"]
    assert_nil body["assigned_admin"]
  end

  test "user follow-up: added to the same inquiry; a resolved inquiry goes back to open" do
    inquiry = Inquiry.submit!(user: @user, category: "training_log", subject: "記録が消えた", body: "最初の内容")
    theirs = Inquiry.submit!(user: @other, category: "other", subject: "他人", body: "他人")
    inquiry.update!(status: :resolved)

    login_user(@user)
    post "/api/my/inquiries/#{theirs.id}/messages", params: { body: "x" }, headers: HEADERS, as: :json
    assert_response :not_found
    post "/api/my/inquiries/#{inquiry.id}/messages", params: { body: "" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content

    post "/api/my/inquiries/#{inquiry.id}/messages", params: { body: "まだ解決していません" }, headers: HEADERS, as: :json
    assert_response :created
    assert inquiry.reload.open?
    assert_equal [ "最初の内容", "まだ解決していません" ], inquiry.messages.pluck(:body)
    assert_equal %w[created user_replied status_changed], inquiry.events.pluck(:action)

    inquiry.update!(status: :in_progress)
    post "/api/my/inquiries/#{inquiry.id}/messages", params: { body: "補足です" }, headers: HEADERS, as: :json
    assert inquiry.reload.in_progress?, "only a resolved inquiry is reopened"
  end

  test "setting or changing the expected reply date saves it and emails the user" do
    inquiry = Inquiry.submit!(user: @user, category: "purchase", subject: "返金について", body: "本文")
    login_admin(@manager)

    assert_enqueued_emails 1 do
      patch "/api/admin/inquiries/#{inquiry.id}", params: { status: "in_progress", expected_reply_on: "2026-12-03" },
                                                  headers: HEADERS, as: :json
    end
    assert_equal Date.new(2026, 12, 3), inquiry.reload.expected_reply_on
    assert_includes inquiry.events.pluck(:action), "expected_reply_set"
    mail = InquiryMailer.expected_reply_date(inquiry).deliver_now
    assert_includes mail.text_part.decoded, "2026年12月3日"

    assert_no_enqueued_emails do
      patch "/api/admin/inquiries/#{inquiry.id}", params: { assigned_admin_id: @manager.id }, headers: HEADERS, as: :json
    end

    # Even if queuing the email fails, the new date is saved.
    InquiryMailer.define_singleton_method(:expected_reply_date) { |*| raise "mail queue is down" }
    begin
      patch "/api/admin/inquiries/#{inquiry.id}", params: { expected_reply_on: "2026-12-05" }, headers: HEADERS, as: :json
    ensure
      InquiryMailer.singleton_class.send(:remove_method, :expected_reply_date)
    end
    assert_response :ok
    assert_equal Date.new(2026, 12, 5), inquiry.reload.expected_reply_on

    login_user(@user)
    get "/api/my/inquiries/#{inquiry.id}"
    assert_equal "2026-12-05", response.parsed_body.dig("inquiry", "expected_reply_on")
  end

  test "no-login contact form gives the same answer for unknown, existing and suspended accounts" do
    @other.account_suspensions.create!(suspended_by: AdminUser.create!(email_address: "s@example.com", name: "S",
                                                                       password: PASSWORD), user_reason: "x", starts_at: Time.current)
    responses = [ "nobody@example.com", @user.email_address, @other.email_address ].map do |email|
      assert_enqueued_emails 1 do
        post "/api/contact", headers: HEADERS, as: :json,
             params: { contact: { contact_email: email, contact_name: "山田", category: "account",
                                  subject: "ログインできません", body: "<b>停止</b>の理由を知りたい" } }
      end
      assert_response :created
      response.parsed_body.except("reception_number")
    end
    assert_equal 1, responses.uniq.size, "responses must not reveal account existence or suspension"

    guest = Inquiry.guest.order(:id).last
    assert_nil guest.user_id
    assert_equal @other, guest.matched_user
    mail = InquiryMailer.received(guest).deliver_now
    assert_equal [ @other.email_address ], mail.to
    assert_not_includes mail.text_part.decoded, "停止", "guest acknowledgement does not repeat the inquiry text"
    assert_not_includes mail.text_part.decoded, "ログインできません"

    # Guest inquiries never appear in the matched account's own list.
    login_user(@user)
    get "/api/my/inquiries"
    assert_empty response.parsed_body["inquiries"]

    # Operators see the match; the email only with the personal information permission.
    login_admin(@manager)
    get "/api/admin/inquiries/#{guest.id}"
    body = response.parsed_body["inquiry"]
    assert_equal "guest", body["source"]
    assert_equal true, body.dig("matched_user", "suspended")
    assert_nil body["contact_email"]

    post "/api/contact", params: { contact: { contact_email: "bad", category: "x", subject: "", body: "" } },
                         headers: HEADERS, as: :json
    assert_response :unprocessable_content
  end

  test "records are kept even if queuing or sending the email fails" do
    login_user(@user)
    # Make building/queuing the confirmation email fail.
    InquiryMailer.define_singleton_method(:received) { |*| raise "mail queue is down" }
    begin
      post "/api/my/inquiries", params: { inquiry: { category: "other", subject: "失敗テスト", body: "本文" } },
                                headers: HEADERS, as: :json
    ensure
      InquiryMailer.singleton_class.send(:remove_method, :received)
    end
    assert_response :created
    inquiry = Inquiry.find_by!(subject: "失敗テスト")

    ActionMailer::Base.add_delivery_method :failing, FailingDelivery
    original = ActionMailer::Base.delivery_method
    ActionMailer::Base.delivery_method = :failing
    begin
      login_admin(@manager)
      perform_enqueued_jobs do
        post "/api/admin/inquiries/#{inquiry.id}/replies", params: { body: "SMTP 障害中の返信" }, headers: HEADERS, as: :json
      end
      assert_response :created
    ensure
      ActionMailer::Base.delivery_method = original
    end
    assert_equal [ "本文", "SMTP 障害中の返信" ], inquiry.reload.messages.pluck(:body)
  end

  private
    def login_user(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end

    def login_admin(admin)
      post "/api/admin/session", params: { email_address: admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
    end
end
