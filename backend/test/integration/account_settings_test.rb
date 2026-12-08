require "test_helper"

# 段階1：メールアドレスの変更（1-1）とプロフィール画像（1-2）。
class AccountSettingsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  START = Time.zone.local(2026, 12, 7, 10, 0, 0)
  PNG_1PX = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")

  setup do
    travel_to START
    @user = users(:one)
    @user.update!(nickname: "利用者A", email_verified_at: Time.current)
  end

  # ---- 1-1 ----
  test "1-1: the new address is confirmed from its link; the old address is told; other sessions end" do
    login(@user)
    other = @user.sessions.create!(user_agent: "other", ip_address: "127.0.0.2")
    post "/api/my/email_change", params: { current_password: "wrong", email_address: "new@example.com" }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("current_password")

    assert_enqueued_email_with AccountMailer, :email_change_confirmation, args: [ @user ] do
      post "/api/my/email_change", params: { current_password: "password", email_address: " New@Example.com " }, headers: HEADERS, as: :json
    end
    assert_response :ok
    assert_equal [ "one@example.com", "new@example.com" ], [ @user.reload.email_address, @user.unconfirmed_email ], "not changed yet"
    assert_equal "new@example.com", response.parsed_body["user"]["unconfirmed_email"]
    mail = AccountMailer.email_change_confirmation(@user)
    assert_equal [ "new@example.com" ], mail.to
    token = CGI.unescape(mail.text_part.body.to_s[%r{/confirm-email-change\?token=(\S+)}, 1])

    assert_enqueued_email_with AccountMailer, :email_changed, args: [ @user, "one@example.com" ] do
      post "/api/email_change_confirmation", params: { token: token }, headers: HEADERS, as: :json
    end
    assert_response :ok
    @user.reload
    assert_equal [ "new@example.com", nil ], [ @user.email_address, @user.unconfirmed_email ]
    assert @user.email_verified?
    assert_not Session.exists?(other.id), "other devices are logged out"
    get "/api/session"
    assert_response :ok, "this browser stays logged in"
    notice = AccountMailer.email_changed(@user, "one@example.com")
    assert_equal [ "one@example.com" ], notice.to
    assert_match "お心当たりがない場合", notice.text_part.body.to_s

    post "/api/email_change_confirmation", params: { token: token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content, "the link is used up"
  end

  test "1-1: taken addresses (also a withdrawn user's) give the sign-up error; expired and replaced links fail" do
    other = users(:two)
    sign_up_error = registration_error(other.email_address)
    login(@user)
    post "/api/my/email_change", params: { current_password: "password", email_address: other.email_address }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ sign_up_error ], response.parsed_body["errors"]["email_address"]

    UserWithdrawal.new(other).call!(kind: "self")
    post "/api/my/email_change", params: { current_password: "password", email_address: other.email_address }, headers: HEADERS, as: :json
    assert_equal [ sign_up_error ], response.parsed_body["errors"]["email_address"], "same answer for a withdrawn user's address"

    post "/api/my/email_change", params: { current_password: "password", email_address: "first@example.com" }, headers: HEADERS, as: :json
    first_token = @user.reload.generate_token_for(:email_change)
    travel 1.minute
    post "/api/my/email_change", params: { current_password: "password", email_address: "second@example.com" }, headers: HEADERS, as: :json
    post "/api/email_change_confirmation", params: { token: first_token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content, "replaced by the newer request"

    second_token = @user.reload.generate_token_for(:email_change)
    travel 24.hours + 1.minute
    post "/api/email_change_confirmation", params: { token: second_token }, headers: HEADERS, as: :json
    assert_response :unprocessable_content, "expired"
    assert_equal "one@example.com", @user.reload.email_address
  end

  # ---- 1-2 ----
  test "1-2: JPEG / PNG / WebP up to 2MB; checked by content; served by public id; deleted on request" do
    login(@user)
    post "/api/my/avatar", params: { avatar: upload("fake.png", "not really an image", "image/png") }, headers: HEADERS
    assert_response :unprocessable_content
    assert_equal [ "JPEG・PNG・WebP の画像を選んでください" ], response.parsed_body["errors"]["avatar"]
    post "/api/my/avatar", params: { avatar: upload("big.png", PNG_1PX + ("0" * 2.megabytes), "image/png") }, headers: HEADERS
    assert_response :unprocessable_content
    assert_equal [ "画像は2MBまでです" ], response.parsed_body["errors"]["avatar"]

    post "/api/my/avatar", params: { avatar: upload("私の写真 one@example.com.png", PNG_1PX, "image/png") }, headers: HEADERS
    assert_response :ok
    url = response.parsed_body["user"]["avatar_url"]
    assert_match %r{\A/api/avatars/[a-z0-9]{16}\?v=\w+\z}, url
    assert_not_includes url, @user.id.to_s + "?"
    assert_not_includes url, "example.com"
    assert_equal "avatar.png", @user.reload.avatar.filename.to_s, "the original file name is not kept"

    delete "/api/session", headers: HEADERS
    get url
    assert_response :ok
    assert_equal "image/png", response.media_type
    assert_equal PNG_1PX.bytes, response.body.bytes

    login(@user)
    delete "/api/my/avatar", headers: HEADERS
    assert_response :ok
    assert_nil response.parsed_body["user"]["avatar_url"]
    get url
    assert_response :not_found
  end

  test "1-2: shown on the public program page; hidden after withdrawal and deleted with the personal data" do
    @user.avatar.attach(io: StringIO.new(PNG_1PX), filename: "avatar.png", content_type: "image/png")
    program = @user.programs.create!(title: "脚の日", status: :published, published_at: Time.current, price: 3000,
                                     days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [ ProgramExercise.new(position: 1, name: "スクワット") ]) ])
    get "/api/programs/#{program.id}"
    assert_equal @user.avatar_path, response.parsed_body["program"]["creator"]["avatar_url"]

    path = @user.avatar_path
    UserWithdrawal.new(@user).call!(kind: "self")
    get path
    assert_response :not_found, "not served after withdrawal"
    assert_nil @user.reload.avatar_path
    assert @user.avatar.attached?, "kept during the retention period"

    travel 1.year + 1.minute
    WithdrawnUserPurge.run
    assert_not @user.reload.avatar.attached?
    assert_equal 0, ActiveStorage::Blob.count
  end

  private
    def upload(name, bytes, type)
      file = Tempfile.new([ "upload", File.extname(name) ])
      file.binmode
      file.write(bytes)
      file.rewind
      Rack::Test::UploadedFile.new(file.path, type, true, original_filename: name)
    end

    def registration_error(email)
      post "/api/registration", params: { user: { email_address: email, password: "password-123", password_confirmation: "password-123",
                                                  birth_date: "1995-05-05", training_started_on: "2018-01-01" } }, headers: HEADERS, as: :json
      response.parsed_body["errors"]["email_address"].first
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end
end
