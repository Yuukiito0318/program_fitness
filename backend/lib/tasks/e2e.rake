# Data for the browser E2E checks (frontend: npm run e2e).
#
# Runs ONLY in the test environment connected to the dedicated database "program_fitness_e2e"
# (RAILS_ENV=test DB_TEST_NAME=program_fitness_e2e). Anywhere else it aborts without touching anything, so the
# development database (manual-check data) and the unit-test database are never changed.
# The passwords below are dummies used only by the E2E checks.
#
#   RAILS_ENV=test DB_TEST_NAME=program_fitness_e2e ruby bin/rails db:drop db:create db:schema:load e2e:seed
namespace :e2e do
  E2E_DATABASE = "program_fitness_e2e".freeze
  E2E_USER_PASSWORD = "e2e-password-1234".freeze
  E2E_ADMIN_PASSWORD = "e2e-admin-password".freeze

  def e2e_guard!
    database = ActiveRecord::Base.connection_db_config.database
    return if Rails.env.test? && database == E2E_DATABASE

    abort "e2e:seed は RAILS_ENV=test かつ DB_TEST_NAME=#{E2E_DATABASE} のときだけ実行できます（現在：#{Rails.env} / #{database}）。"
  end

  def e2e_user(email, nickname, birth_date: "1990-01-01", training_started_on: "2015-01-01", identity: false)
    User.create!(email_address: email, password: E2E_USER_PASSWORD, nickname: nickname, birth_date: birth_date,
                 training_started_on: training_started_on, email_verified_at: Time.current,
                 identity_verified_demo_at: identity ? Time.current : nil)
  end

  def e2e_program(seller, title, price)
    seller.programs.create!(
      title: title, description: "#{title}の内容（E2E用）", target_audience: "中級者", equipment: "バーベル",
      category: "hypertrophy", duration_value: 4, duration_unit: "week", split_method: "上下分割", price: price,
      status: :published, published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1 下半身", exercises: [
        ProgramExercise.new(position: 1, name: "スクワット", sets: 5, reps: "5", weight: "100kg"),
        ProgramExercise.new(position: 2, name: "ルーマニアンデッドリフト", sets: 3, reps: "8〜10", weight: "80kg")
      ]) ]
    )
  end

  # The token of an operator's invitation link (A2) or password-reset link (P2), for the E2E checks: test-environment
  # emails are never sent, so the checks take the link this way. Only in the dedicated E2E database.
  #   RAILS_ENV=test DB_TEST_NAME=program_fitness_e2e ruby bin/rails e2e:invitation_token EMAIL=new@e2e.test [PURPOSE=password_reset]
  desc "Print an operator's invitation / password-reset token (only in the dedicated E2E database)"
  task invitation_token: :environment do
    e2e_guard!
    admin = AdminUser.find_by!(email_address: ENV["EMAIL"].to_s.strip.downcase)
    purpose = ENV.fetch("PURPOSE", "invitation")
    abort "PURPOSE は invitation か password_reset です。" unless %w[invitation password_reset].include?(purpose)
    abort "この運営者は招待中ではありません。" if purpose == "invitation" && !admin.invited?
    abort "この運営者にはパスワード再設定のメールが送られていません。" if purpose == "password_reset" && admin.password_reset_sent_at.nil?

    puts "TOKEN=#{admin.generate_token_for(purpose.to_sym)}"
  end

  # The token of a user's email-change confirmation link (段階1 1-1), for the E2E checks (emails are never sent).
  #   RAILS_ENV=test DB_TEST_NAME=program_fitness_e2e ruby bin/rails e2e:email_change_token EMAIL=user@e2e.test
  desc "Print a user's email-change token (only in the dedicated E2E database)"
  task email_change_token: :environment do
    e2e_guard!
    user = User.find_by!(email_address: ENV["EMAIL"].to_s.strip.downcase)
    abort "このユーザーにはメールアドレスの変更の申請がありません。" if user.unconfirmed_email.blank?

    puts "TOKEN=#{user.generate_token_for(:email_change)}"
  end

  # 段階3: an order bought on the screen belongs to this week, whose payment day has not come. Moves it 14 days back.
  #   RAILS_ENV=test DB_TEST_NAME=program_fitness_e2e ruby bin/rails e2e:backdate_order ORDER=<order number>
  desc "Move an order's purchase date 14 days back (only in the dedicated E2E database)"
  task backdate_order: :environment do
    e2e_guard!
    order = DemoProgramAccess.find_by!(order_number: ENV["ORDER"].to_s.strip)
    order.update_columns(purchased_at: order.purchased_at - 14.days)
    puts "BACKDATED=#{order.order_number}"
  end

  desc "Load data for the browser E2E checks (only into the dedicated E2E database)"
  task seed: :environment do
    e2e_guard!

    seller = e2e_user("seller@e2e.test", "E2E販売者", identity: true)
    buyer = e2e_user("buyer@e2e.test", "E2E購入者")
    e2e_user("young@e2e.test", "E2E未成年", birth_date: 17.years.ago.to_date, training_started_on: 4.years.ago.to_date)
    e2e_user("reporter@e2e.test", "E2E通報者")
    author = e2e_user("author@e2e.test", "E2Eレビュアー")

    admin = AdminUser.create!(email_address: "admin@e2e.test", name: "E2E運営（全権限）", password: E2E_ADMIN_PASSWORD,
                      personal_info_access: true, user_management_access: true, news_management_access: true,
                      inquiry_management_access: true, refund_view_access: true, refund_decision_access: true,
                      operator_management_access: true, payout_management_access: true, csv_export_access: true)
    AdminUser.create!(email_address: "staff@e2e.test", name: "E2E運営（権限なし）", password: E2E_ADMIN_PASSWORD)
    # An operator who was invited but has not set a password (screenshot of the password-setting screen)
    AdminUser.invite!(name: "E2E招待中の運営者", email_address: "invited@e2e.test", permissions: {}, invited_by: admin)
    # P1 / P2: operators used only by the password flows (so the shared E2E operators keep their passwords)
    AdminUser.create!(email_address: "pw@e2e.test", name: "E2Eパスワード変更", password: E2E_ADMIN_PASSWORD)
    AdminUser.create!(email_address: "reset@e2e.test", name: "E2Eパスワード再設定", password: E2E_ADMIN_PASSWORD)
    AdminUser.create!(email_address: "reset-screen@e2e.test", name: "E2E再設定の画面", password: E2E_ADMIN_PASSWORD,
                      password_reset_sent_at: Time.current)

    legs = e2e_program(seller, "E2E 脚の日", 3000)     # search / purchase flow, existing review to report
    e2e_program(seller, "E2E 腕の日", 500)             # konbini is not selectable under 1,000 JPY
    chest = e2e_program(seller, "E2E 胸の日", 3000)    # review flow: order purchased 11 days ago
    shoulders = e2e_program(seller, "E2E 肩の日", 3000) # refund flow: order purchased 1 hour ago
    back = e2e_program(seller, "E2E 背中の日", 3000)   # operator suspension flow

    DemoProgramAccess.grant!(user: buyer, program: chest, purchased_at: 11.days.ago)
    DemoProgramAccess.grant!(user: buyer, program: shoulders, purchased_at: 1.hour.ago)
    DemoProgramAccess.grant!(user: buyer, program: back, purchased_at: 2.days.ago)

    author_order = DemoProgramAccess.grant!(user: author, program: legs, purchased_at: 12.days.ago)
    Review.create!(demo_program_access: author_order, program: legs, user: author, rating: 2,
                   body: "E2E の既存レビュー（通報の確認用）")

    # 段階2 2-2: a program with 3 reviews (average 4.0), so it is in the recommended programs on the home page
    recommended = e2e_program(seller, "E2E おすすめの日", 3000)
    [ 5, 4, 3 ].each_with_index do |rating, i|
      reviewer = e2e_user("reviewer#{i + 1}@e2e.test", "E2Eおすすめ投稿者#{i + 1}")
      order = DemoProgramAccess.grant!(user: reviewer, program: recommended, purchased_at: 12.days.ago)
      Review.create!(demo_program_access: order, program: recommended, user: reviewer, rating: rating,
                     body: "E2E おすすめのレビュー#{i + 1}")
    end

    # 退会 (withdrawal flows): a user who downloads the CSV and withdraws, a seller who withdraws while a buyer keeps
    # the purchase, and a user the operator withdraws.
    leaver = e2e_user("leaver@e2e.test", "E2E退会する人")
    leaver_order = DemoProgramAccess.grant!(user: leaver, program: legs, purchased_at: 3.days.ago)
    TrainingLog.new(user: leaver, demo_program_access: leaver_order, trained_on: 2.days.ago.to_date, note: "E2E 体調よし").tap do |log|
      log.replace_exercises([ { key: "d1e1", sets: [ { weight: 100, reps: 5 }, { weight: 100, reps: 5 } ] } ])
      log.save!
    end
    quitter = e2e_user("quitter@e2e.test", "E2E退会する販売者", identity: true)
    quitter_program = e2e_program(quitter, "E2E 退会販売者の日", 3000)
    DemoProgramAccess.grant!(user: buyer, program: quitter_program, purchased_at: 5.days.ago)
    e2e_user("target@e2e.test", "E2E退会処理の対象")
    e2e_user("mailchange@e2e.test", "E2Eメール変更") # 段階1 1-1 / 1-2
    e2e_user("history@e2e.test", "E2E変更履歴", training_started_on: 1.year.ago.to_date) # 4-3 (training: 1 year)
    # ダイエット・健康系（D1〜D9）: 18歳以上・トレーニング歴1年の購入者（ダイエット・健康は買える、筋トレは買えない）と、
    # ダイエット・健康のプログラム（時間・距離・食事のメモあり）
    e2e_user("beginner@e2e.test", "E2E初心者", birth_date: 25.years.ago.to_date, training_started_on: 1.year.ago.to_date)
    seller.programs.create!(
      title: "E2E 歩く日", description: "E2E 歩く日の内容（E2E用）", target_audience: "運動を始めたい人", equipment: "なし",
      genre: "diet", category: "cardio", duration_value: 4, duration_unit: "week", price: 1500,
      status: :published, published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1 歩く", meal_note: "朝：たんぱく質を多めに
夜：野菜を中心に", exercises: [
        ProgramExercise.new(position: 1, name: "ウォーキング", duration_minutes: 30, distance_km: 2.5),
        ProgramExercise.new(position: 2, name: "スクワット（自重）", sets: 3, reps: "15")
      ]) ]
    )
    seller.programs.create!(
      title: "E2E ストレッチの日", description: "E2E ストレッチの日の内容（E2E用）", target_audience: "体をほぐしたい人",
      equipment: "ヨガマット", genre: "health", category: "stretch", duration_value: 2, duration_unit: "week", price: 800,
      status: :published, published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1 全身", exercises: [
        ProgramExercise.new(position: 1, name: "全身ストレッチ", duration_minutes: 10)
      ]) ]
    )
    # A diet draft that meets every sale condition: the final confirmation with the D8 agreement (screenshots)
    seller.programs.create!(
      title: "E2E ダイエット下書き", description: "E2E ダイエット下書きの内容（E2E用）", target_audience: "運動を始めたい人",
      equipment: "なし", genre: "diet", category: "diet_and_exercise", duration_value: 1, duration_unit: "month", price: 2000,
      status: :draft,
      days: [ ProgramDay.new(position: 1, name: "Day1", meal_note: "間食は果物にする", exercises: [
        ProgramExercise.new(position: 1, name: "ジョギング", duration_minutes: 20, distance_km: 3)
      ]) ]
    )
    # 段階3: a seller used only by the sales / payment flow (the buyer buys on the screen), so its amounts are exact
    payout_seller = e2e_user("payout-seller@e2e.test", "E2E支払いの販売者", identity: true)
    e2e_program(payout_seller, "E2E 支払いの日", 1999)
    # F6: a review by a user who has already withdrawn (shown as 退会したユーザー, no "投稿者を通報する")
    gone = e2e_user("gone@e2e.test", "E2E退会済みのレビュアー")
    arms = Program.find_by!(title: "E2E 腕の日")
    gone_order = DemoProgramAccess.grant!(user: gone, program: arms, purchased_at: 12.days.ago)
    Review.create!(demo_program_access: gone_order, program: arms, user: gone, rating: 3,
                   body: "E2E 退会した人のレビュー（通報ボタンの確認用）")
    UserWithdrawal.new(gone).call!(kind: "self")

    # So every admin list has at least one row (card layout check at 375px)
    Inquiry.submit!(user: buyer, category: "purchase", subject: "E2E 購入についての問い合わせ",
                    body: "E2E の問い合わせ（運営画面の一覧の確認用）")
    NewsArticle.create!(title: "E2E のお知らせ", body: "E2E のニュース本文（一覧の確認用）", category: "training",
                        created_by: admin, updated_by: admin).publish!(admin)

    puts "E2E のデータを入れました（#{E2E_DATABASE}）：ユーザー#{User.count}人、プログラム#{Program.count}件、デモ注文#{DemoProgramAccess.count}件"
  end
end
