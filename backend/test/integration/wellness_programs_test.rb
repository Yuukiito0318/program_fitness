require "test_helper"

# ダイエット・健康系のプログラム（2026-12-12 の決定 D1〜D9）: 段階A（データとサーバー）
class WellnessProgramsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze

  setup do
    travel_to Time.zone.local(2026, 12, 13, 10, 0, 0)
    @seller = make_user("seller-w@example.com", "販売者W", identity: true)
    # 20歳・トレーニング歴1年: ダイエット・健康は買える、筋トレは買えない（D6）
    @beginner = make_user("beginner-w@example.com", "初心者W", training_started_on: "2025-11-01")
    @minor = make_user("minor-w@example.com", "未成年W", birth_date: "2010-01-01")
    @veteran = make_user("veteran-w@example.com", "経験者W")
  end

  test "D1: existing programs are 筋トレ, and a program created without a genre is 筋トレ" do
    legacy = @seller.programs.create!(title: "以前のプログラム")
    assert_equal "training", legacy.genre
    assert_equal "筋トレ", legacy.genre_label
    login(@seller)
    post "/api/my/programs", params: { program: { title: "ジャンルなし" } }, headers: HEADERS, as: :json
    assert_response :created
    assert_equal [ "training", "筋トレ" ], response.parsed_body["program"].values_at("genre", "genre_label")
  end

  test "D2: the category must belong to the genre (checked on the server)" do
    login(@seller)
    post "/api/my/programs", params: { program: { title: "組み合わせ違い", genre: "diet", category: "power" } }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_includes response.parsed_body["errors"]["category"].join, "「ダイエット」の区分ではありません"

    post "/api/my/programs", params: { program: { title: "ジャンル不正", genre: "sleep" } }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("genre")

    { "diet" => %w[cardio diet_training diet_and_exercise], "health" => %w[stretch yoga posture fitness],
      "training" => %w[power hypertrophy balance] }.each do |genre, categories|
      categories.each do |category|
        post "/api/my/programs", params: { program: { title: "#{genre}-#{category}", genre: genre, category: category } },
                                 headers: HEADERS, as: :json
        assert_response :created, "#{genre} #{category}"
      end
    end
    post "/api/my/programs", params: { program: { title: "健康に筋肥大", genre: "health", category: "hypertrophy" } }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
  end

  test "D3: time, distance and the meal note are saved and returned; their ranges are checked" do
    login(@seller)
    post "/api/my/programs", headers: HEADERS, as: :json, params: { program: {
      title: "歩く日", genre: "diet", category: "cardio",
      days: [ { name: "Day1", meal_note: "朝：ごはん少なめ\n夜：野菜多め",
                exercises: [ { name: "ウォーキング", duration_minutes: 30, distance_km: "2.5" },
                             { name: "スクワット", sets: 3, reps: "10", duration_minutes: "", distance_km: "" } ] } ]
    } }
    assert_response :created
    day = response.parsed_body["program"]["days"].sole
    assert_equal "朝：ごはん少なめ\n夜：野菜多め", day["meal_note"]
    walk, squat = day["exercises"]
    assert_equal [ "ウォーキング", 30, 2.5 ], walk.values_at("name", "duration_minutes", "distance_km")
    assert_equal [ nil, nil ], squat.values_at("duration_minutes", "distance_km")

    # A day with only a meal note is kept (not skipped as an empty row)
    id = response.parsed_body["program"]["id"]
    patch "/api/my/programs/#{id}", headers: HEADERS, as: :json,
          params: { program: { days: [ { name: "", meal_note: "食事だけの日", exercises: [] } ] } }
    assert_response :unprocessable_content, "a day still needs its name"

    [ [ { duration_minutes: 0 }, "duration_minutes" ], [ { duration_minutes: 601 }, "duration_minutes" ],
      [ { distance_km: "100.01" }, "distance_km" ], [ { distance_km: "1.234" }, "distance_km" ],
      [ { distance_km: "0" }, "distance_km" ] ].each do |values, field|
      patch "/api/my/programs/#{id}", headers: HEADERS, as: :json,
            params: { program: { days: [ { name: "Day1", exercises: [ { name: "歩く" }.merge(values) ] } ] } }
      assert_response :unprocessable_content, values.inspect
      assert response.parsed_body["errors"].keys.any? { |k| k.end_with?(field) }, "#{values.inspect} #{response.parsed_body['errors']}"
    end
    patch "/api/my/programs/#{id}", headers: HEADERS, as: :json,
          params: { program: { days: [ { name: "Day1", meal_note: "あ" * 1001, exercises: [ { name: "歩く" } ] } ] } }
    assert_response :unprocessable_content
  end

  test "missing items: 分割法 is not required for diet / health (assumption), still required for 筋トレ" do
    diet = complete_program(genre: "diet", category: "cardio", split_method: "")
    training = complete_program(genre: "training", category: "power", split_method: "")
    assert_not_includes diet.missing_items, "分割法"
    assert_empty diet.missing_items
    assert_includes training.missing_items, "分割法"
  end

  test "D8: a diet / health program needs the no-claims agreement to start the sale; 筋トレ does not" do
    diet = complete_program(genre: "diet", category: "cardio", status: :draft)
    login(@seller)
    get "/api/my/programs/#{diet.id}/sale"
    assert_includes response.parsed_body["no_claims_agreement"], "効果を断定する表現"

    post "/api/my/programs/#{diet.id}/sale", params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :unprocessable_content
    failed = response.parsed_body["checks"].reject { |c| c["met"] }.map { |c| c["key"] }
    assert_equal [ "agreed_no_claims" ], failed
    assert diet.reload.draft?

    post "/api/my/programs/#{diet.id}/sale", params: { agreed: true, agreed_no_claims: true }, headers: HEADERS, as: :json
    assert_response :ok
    assert diet.reload.published?

    training = complete_program(genre: "training", category: "power", status: :draft)
    get "/api/my/programs/#{training.id}/sale"
    assert_nil response.parsed_body["no_claims_agreement"]
    post "/api/my/programs/#{training.id}/sale", params: { agreed: true }, headers: HEADERS, as: :json
    assert_response :ok
  end

  test "D6: diet / health need 18+ only; 筋トレ needs 18+ and 3 years; under 18 cannot buy any genre" do
    diet = complete_program(genre: "diet", category: "cardio")
    health = complete_program(genre: "health", category: "yoga")
    training = complete_program(genre: "training", category: "power")

    login(@beginner)
    [ diet, health ].each do |program|
      buy(program)
      assert_response :created, program.genre
    end
    buy(training)
    assert_response :forbidden
    assert_equal "purchase_requirements_not_met", response.parsed_body["code"]
    assert_includes response.parsed_body["error"], "18歳以上・トレーニング歴3年以上"

    login(@minor)
    [ diet, health, training ].each do |program|
      buy(program)
      assert_response :forbidden, program.genre
      assert_equal "purchase_requirements_not_met", response.parsed_body["code"]
    end
    assert_equal 0, @minor.demo_program_accesses.count

    login(@veteran)
    buy(training)
    assert_response :created

    get "/api/programs/#{diet.id}"
    body = response.parsed_body["program"]
    assert_equal [ "diet", "ダイエット", "18歳以上" ], body.values_at("genre", "genre_label", "purchase_requirements_label")
    assert_equal Program::WELLNESS_NOTICE, body["wellness_notice"]
    get "/api/programs/#{training.id}"
    assert_nil response.parsed_body["program"]["wellness_notice"]
  end

  test "the snapshot keeps the genre and the new fields; an old snapshot without them is 筋トレ and still works" do
    diet = complete_program(genre: "diet", category: "cardio")
    access = DemoProgramAccess.grant!(user: @beginner, program: diet)
    assert_equal "diet", access.snapshot["genre"]
    assert_equal "朝は軽く", access.days.first["meal_note"]
    assert_equal [ 30, 2.5 ], access.days.first["exercises"].first.values_at("duration_minutes", "distance_km")

    # The live program changes later; the buyer keeps the purchase-time content
    diet.update_columns(genre: "health")
    login(@beginner)
    get "/api/my/purchases/#{access.id}"
    purchase = response.parsed_body["purchase"]
    assert_equal [ "diet", "ダイエット", Program::WELLNESS_NOTICE ], purchase.values_at("genre", "genre_label", "wellness_notice")
    assert_equal "朝は軽く", purchase["content"]["days"].first["meal_note"]

    old = DemoProgramAccess.grant!(user: @veteran, program: complete_program(genre: "training", category: "power", title: "古い注文"))
    old.update_columns(snapshot: old.snapshot.except("genre").merge(
      "days" => old.snapshot["days"].map { |d| d.except("meal_note").merge("exercises" => d["exercises"].map { |e| e.except("duration_minutes", "distance_km") }) }
    ))
    login(@veteran)
    get "/api/my/purchases/#{old.id}"
    assert_equal [ "training", "筋トレ", nil ], response.parsed_body["purchase"].values_at("genre", "genre_label", "wellness_notice")
    get "/api/my/training_programs"
    program = response.parsed_body["programs"].find { |p| p["access_id"] == old.id }
    assert_equal "training", program["genre"]
    post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: {
      program_access_id: old.id, trained_on: Date.current.iso8601, exercises: [ { key: "d1e1", sets: [ { weight: 60, reps: 5 } ] } ]
    } }
    assert_response :created
  end

  test "D4: training logs record time, distance and a meal note (no body weight); at least one of sets / time / distance" do
    diet = complete_program(genre: "diet", category: "cardio")
    access = DemoProgramAccess.grant!(user: @beginner, program: diet)
    login(@beginner)
    post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: {
      program_access_id: access.id, trained_on: Date.current.iso8601, note: "よく眠れた", meal_note: "昼：そば",
      exercises: [ { key: "d1e1", duration_minutes: "３５", distance_km: "3.2" },
                   { key: "d1e2", sets: [ { weight: 0, reps: 15 } ], duration_minutes: "" } ]
    } }
    assert_response :created
    log = response.parsed_body["log"]
    assert_equal "昼：そば", log["meal_note"]
    assert_equal [ [ 35, 3.2, [] ], [ nil, nil, [ { "weight" => 0, "reps" => 15 } ] ] ],
                 log["exercises"].map { |e| e.values_at("duration_minutes", "distance_km", "sets") }
    assert_not log.key?("weight_kg")

    [ { key: "d1e1" }, { key: "d1e1", duration_minutes: "0" }, { key: "d1e1", duration_minutes: "12.5" },
      { key: "d1e1", distance_km: "abc" }, { key: "d1e1", distance_km: "1.555" } ].each do |exercise|
      post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: {
        program_access_id: access.id, trained_on: Date.current.iso8601, exercises: [ exercise ]
      } }
      assert_response :unprocessable_content, exercise.inspect
      assert response.parsed_body["errors"].key?("exercises.0"), exercise.inspect
    end

    get "/api/my/training_logs/export"
    lines = response.body.dup.force_encoding("UTF-8").delete_prefix("﻿").split("\r\n")
    assert_equal "実施日,プログラム名,種目名,セット数,重量（kg）,回数,コメント,時間（分）,距離（km）,食事のメモ", lines[0]
    assert_equal "2026-12-13,ダイエットの日,ウォーキング,0,,,よく眠れた,35,3.2,昼：そば", lines[1]
    assert_equal "2026-12-13,ダイエットの日,プランク,1,0,15,よく眠れた,,,昼：そば", lines[2]
  end

  test "search by genre; the cards show the genre" do
    diet = complete_program(genre: "diet", category: "cardio", title: "検索ダイエット")
    health = complete_program(genre: "health", category: "stretch", title: "検索健康")
    training = complete_program(genre: "training", category: "power", title: "検索筋トレ")
    get "/api/programs", params: { genre: "diet" }
    assert_equal [ diet.id ], response.parsed_body["programs"].map { |p| p["id"] }
    assert_equal "ダイエット", response.parsed_body["programs"].first["genre_label"]
    get "/api/programs", params: { genre: "health", category: "stretch" }
    assert_equal [ health.id ], response.parsed_body["programs"].map { |p| p["id"] }
    get "/api/programs", params: { genre: "training" }
    assert_equal [ training.id ], response.parsed_body["programs"].map { |p| p["id"] }
    get "/api/programs", params: { genre: "unknown" }
    assert_equal 3, response.parsed_body["programs"].size, "an unknown genre is ignored"
  end

  test "meal notes in training logs are deleted one year after withdrawal, like the other log data" do
    access = DemoProgramAccess.grant!(user: @beginner, program: complete_program(genre: "health", category: "yoga"))
    log = @beginner.training_logs.build(demo_program_access: access, trained_on: Date.current, meal_note: "夜：スープ")
    log.replace_exercises([ { key: "d1e1", duration_minutes: 20 } ])
    log.save!
    UserWithdrawal.new(@beginner).call!(kind: "self")
    assert_equal 1, TrainingLog.where(user_id: @beginner.id).count, "kept during the retention period"
    travel 366.days
    WithdrawnUserPurge.run(logger: nil)
    assert_equal 0, TrainingLog.where(user_id: @beginner.id).count
    assert_equal 0, TrainingLogExercise.where(training_log_id: log.id).count
  end

  private
    def make_user(email, nickname, birth_date: "2006-01-01", training_started_on: "2015-01-01", identity: false)
      User.create!(email_address: email, password: "password", birth_date: birth_date, training_started_on: training_started_on,
                   nickname: nickname, email_verified_at: Time.current, identity_verified_demo_at: identity ? Time.current : nil)
    end

    def complete_program(genre:, category:, status: :published, split_method: "全身", title: nil)
      second = genre == "diet" ? "プランク" : "伸ばす"
      @seller.programs.create!(
        title: title || (genre == "diet" ? "ダイエットの日" : "#{genre}の日"), description: "内容", target_audience: "初心者",
        equipment: "なし", genre: genre, category: category, duration_value: 4, duration_unit: "week", split_method: split_method,
        price: 1500, status: status, published_at: status == :draft ? nil : 1.day.ago,
        days: [ ProgramDay.new(position: 1, name: "Day1", meal_note: "朝は軽く", exercises: [
          ProgramExercise.new(position: 1, name: "ウォーキング", duration_minutes: 30, distance_km: 2.5),
          ProgramExercise.new(position: 2, name: second, sets: 3)
        ]) ]
      )
    end

    def buy(program)
      post "/api/my/demo_orders", params: { demo_order: { program_id: program.id, payment_method: "card" } }, headers: HEADERS, as: :json
    end

    def login(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end
end
