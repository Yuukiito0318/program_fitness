require "test_helper"

# Saving drafts from the editor: rows where nothing was entered are ignored (the form starts with one empty
# day and exercise), partly filled rows are still validated, and errors point at the row as it was sent.
class ProgramDraftsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze

  setup do
    @seller = users(:one)
    post "/api/session", params: { email_address: @seller.email_address, password: "password" }, headers: HEADERS, as: :json
    assert_response :created
  end

  test "a draft can be saved with only a title (the editor's empty default exercise row is ignored)" do
    post "/api/my/programs", params: payload(days: [ form_default_day ]), headers: HEADERS, as: :json
    assert_response :created
    program = Program.find(response.parsed_body["program"]["id"])
    assert program.draft?
    assert_equal "タイトルだけの下書き", program.title
    # The pre-filled day name "Day1" is kept as entered; only the empty exercise row is dropped.
    assert_equal [ [ "Day1", 0 ] ], program.days.map { |d| [ d.name, d.exercises.size ] }
    assert_includes response.parsed_body["program"]["missing_items"], "トレーニング日と種目", "sale conditions are unchanged"
  end

  test "a day where nothing was entered at all is not saved" do
    post "/api/my/programs", params: payload(days: [ blank_day, form_default_day.merge(name: "Day2") ]), headers: HEADERS, as: :json
    assert_response :created
    program = Program.find(response.parsed_body["program"]["id"])
    assert_equal [ [ 1, "Day2" ] ], program.days.map { |d| [ d.position, d.name ] }
  end

  test "a day with a name keeps only its filled exercises (empty exercise rows are skipped)" do
    day = { name: "Day1 脚", note: "", exercises: [ blank_exercise, blank_exercise.merge(name: "スクワット", sets: 5), blank_exercise ] }
    post "/api/my/programs", params: payload(days: [ day ]), headers: HEADERS, as: :json
    assert_response :created
    program = Program.find(response.parsed_body["program"]["id"])
    assert_equal [ "Day1 脚" ], program.days.map(&:name)
    assert_equal [ [ 1, "スクワット", 5 ] ], program.days.first.exercises.map { |e| [ e.position, e.name, e.sets ] }

    # Updating works the same way: an all-empty row added to an existing draft is ignored
    patch "/api/my/programs/#{program.id}",
          params: payload(days: [ day.merge(exercises: day[:exercises] + [ blank_exercise ]) ]), headers: HEADERS, as: :json
    assert_response :ok
    assert_equal [ "スクワット" ], program.reload.days.first.exercises.map(&:name)
  end

  test "a partly filled exercise row is still an error, reported at the row index that was sent" do
    days = [
      blank_day,
      { name: "Day2", note: "", exercises: [ blank_exercise, blank_exercise.merge(sets: 3) ] }
    ]
    assert_no_difference "Program.count" do
      post "/api/my/programs", params: payload(days: days), headers: HEADERS, as: :json
    end
    assert_response :unprocessable_content
    errors = response.parsed_body["errors"]
    assert_equal [ "days.1.exercises.1.name" ], errors.keys
    assert_match "種目名を入力してください", errors["days.1.exercises.1.name"].first
  end

  test "a day with only a note (no name) is still an error" do
    post "/api/my/programs", params: payload(days: [ blank_day.merge(name: "", note: "メモだけ") ]), headers: HEADERS, as: :json
    assert_response :unprocessable_content
    assert_equal [ "days.0.name" ], response.parsed_body["errors"].keys
  end

  private
    def payload(days:)
      { program: { title: "タイトルだけの下書き", description: "", target_audience: "", equipment: "", category: "",
                   duration_value: nil, duration_unit: "", split_method: "", price: nil, days: days } }
    end

    def blank_exercise
      { name: "", sets: nil, reps: "", weight: "", rest: "", note: "" }
    end

    # What the new-program form sends for its default day when only the title is filled in.
    def form_default_day
      { name: "Day1", note: "", exercises: [ blank_exercise ] }
    end

    # A day whose name was cleared and where nothing else was entered.
    def blank_day
      { name: "", note: "", exercises: [ blank_exercise ] }
    end
end
