require "test_helper"

# 4-3 ユーザー管理：年齢確認の状態・本人確認（デモ）・トレーニング歴（年数の範囲）での検索と、
# ユーザー情報の変更履歴（変えた項目の名前と日時だけ。値は残さない。退会から1年後の削除で消える）。
class AdminUserSearchAndHistoryTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze
  PASSWORD = "admin-password-123"

  setup do
    travel_to Time.zone.local(2026, 12, 10, 12, 0, 0)
    @admin = AdminUser.create!(email_address: "ops@example.com", name: "運営", password: PASSWORD, personal_info_access: true)
    @veteran = person("veteran", birth: "1990-01-01", start: "2015-01-01", identity: true) # 11 years, met
    @three = person("three", birth: "1990-01-01", start: "2023-12-01")                     # exactly 3 years (36 months)
    @almost = person("almost", birth: "1990-01-01", start: "2024-01-01")                   # 2 years 11 months
    @young = person("young", birth: "2008-12-11", start: "2015-01-01")                     # 17 (18 tomorrow)
    @eighteen = person("eighteen", birth: "2008-12-10", start: "2015-01-01")               # 18 today
  end

  test "search by the age check (self-declared seller requirements)" do
    met = ids(age_check: "met")
    assert_includes met, @veteran.id
    assert_includes met, @three.id
    assert_includes met, @eighteen.id
    assert_not_includes met, @almost.id
    assert_not_includes met, @young.id
    not_met = ids(age_check: "not_met")
    assert_includes not_met, @almost.id
    assert_includes not_met, @young.id
    assert_not_includes not_met, @veteran.id
    # The same rule as the detail screen
    User.where(id: met).find_each { |u| assert u.seller_requirements[:self_declared_requirements_met], u.nickname }
  end

  test "search by identity verification (demo)" do
    assert_includes ids(identity: "verified"), @veteran.id
    assert_not_includes ids(identity: "verified"), @three.id
    assert_includes ids(identity: "unverified"), @three.id
  end

  test "search by training years range (full years from the start month)" do
    assert_equal [ @three.id ].to_set, (ids(training_years_min: 3, training_years_max: 3) & [ @veteran, @three, @almost ].map(&:id)).to_set
    assert_includes ids(training_years_max: 2), @almost.id
    assert_not_includes ids(training_years_max: 2), @three.id
    assert_includes ids(training_years_min: 10), @veteran.id
    assert_not_includes ids(training_years_min: 12), @veteran.id
    ids(training_years_min: 3, training_years_max: 5).each do |id|
      assert_includes 3..5, User.find(id).training_years
    end
  end

  test "a profile change records the item names and the time only, never the values" do
    sign_in_as(@three)
    patch "/api/profile", params: { user: { nickname: "新しい名前", bio: "秘密の自己紹介" } }, headers: HEADERS, as: :json
    assert_response :success
    event = @three.change_events.first
    assert_equal %w[bio nickname].sort, event.fields.sort
    assert_equal Time.current.to_i, event.created_at.to_i
    assert_not_includes event.attributes.to_json, "新しい名前"
    assert_not_includes event.attributes.to_json, "秘密の自己紹介"
    assert_not_includes event.attributes.to_json, "three"

    # Saving without changes records nothing
    assert_no_difference -> { UserChangeEvent.count } do
      patch "/api/profile", params: { user: { nickname: "新しい名前" } }, headers: HEADERS, as: :json
    end

    admin_login
    get "/api/admin/users/#{@three.id}", headers: HEADERS
    history = response.parsed_body["user"]["change_history"]
    assert_equal 1, history.size
    assert_equal %w[ニックネーム 自己紹介].sort, history.first["labels"].sort
    assert_not_includes history.to_json, "新しい名前"
  end

  test "email address, birth date, training start and profile image changes are recorded" do
    @three.update!(email_address: "new@example.com", birth_date: "1991-01-01", training_started_on: "2016-01-01")
    assert_equal %w[birth_date email_address training_started_on].sort, @three.change_events.first.fields.sort

    sign_in_as(@three)
    post "/api/my/avatar", params: { avatar: upload_png }, headers: HEADERS
    assert_response :success
    assert_equal [ "avatar" ], @three.change_events.first.fields
    delete "/api/my/avatar", headers: HEADERS
    assert_equal 3, @three.change_events.count
  end

  test "the change history is deleted with the personal data one year after withdrawal" do
    @three.update!(nickname: "変更")
    UserWithdrawal.new(@three).call!(kind: "self")
    assert_equal 1, @three.change_events.count, "kept during the retention period"
    travel 366.days
    WithdrawnUserPurge.run(logger: nil)
    assert_equal 0, UserChangeEvent.where(user_id: @three.id).count
  end

  private
    PNG_1PX = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")

    def upload_png
      file = Tempfile.new([ "upload", ".png" ])
      file.binmode
      file.write(PNG_1PX)
      file.rewind
      Rack::Test::UploadedFile.new(file.path, "image/png", true, original_filename: "a.png")
    end

    def person(name, birth:, start:, identity: false)
      User.create!(email_address: "#{name}@example.com", password: "password", nickname: name, birth_date: birth,
                   training_started_on: start, email_verified_at: Time.current,
                   identity_verified_demo_at: identity ? Time.current : nil)
    end

    def ids(**query)
      admin_login
      ids = []
      page = 1
      loop do
        get "/api/admin/users", params: query.merge(page: page), headers: HEADERS
        assert_response :success
        body = response.parsed_body
        ids += body["users"].map { |u| u["id"] }
        break if page >= body["total_pages"]

        page += 1
      end
      ids
    end

    def admin_login
      return if @admin_logged_in

      post "/api/admin/session", params: { email_address: @admin.email_address, password: PASSWORD }, headers: HEADERS, as: :json
      assert_response :created
      @admin_logged_in = true
    end
end
