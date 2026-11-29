require "test_helper"

class TrainingLogsTest < ActionDispatch::IntegrationTest
  HEADERS = { "X-Requested-With" => "XMLHttpRequest" }.freeze

  setup do
    @user = users(:one)
    @other = users(:two)
    @program = @other.programs.create!(
      title: "胸の日", status: :published, published_at: Time.current,
      days: [ ProgramDay.new(position: 1, name: "Day1", exercises: [
        ProgramExercise.new(position: 1, name: "ベンチプレス", sets: 3, reps: "8〜10", weight: "80kg"),
        ProgramExercise.new(position: 2, name: "ディップス", sets: 3, reps: "10")
      ]) ]
    )
    @access = DemoProgramAccess.grant!(user: @user, program: @program)
  end

  def valid_params(access_id: @access.id)
    { training_log: { program_access_id: access_id, trained_on: Date.current.iso8601, note: "調子良い",
                      exercises: [ { key: "d1e1", sets: [ { weight: "80", reps: 10 }, { weight: 82.5, reps: "8" } ] } ] } }
  end

  test "records, lists, filters, edits and deletes own logs; snapshot is kept after the program changes" do
    get "/api/my/training_logs"
    assert_response :unauthorized

    login_user(@user)
    get "/api/my/training_programs"
    assert_equal [ "d1e1", "d1e2" ], response.parsed_body["programs"].first["days"].first["exercises"].map { |e| e["key"] }

    post "/api/my/training_logs", params: valid_params, headers: HEADERS, as: :json
    assert_response :created
    log = response.parsed_body["log"]
    assert_equal "ベンチプレス", log["exercises"].first["name"]
    assert_equal [ { "weight" => 80, "reps" => 10 }, { "weight" => 82.5, "reps" => 8 } ], log["exercises"].first["sets"]

    # The program is edited/deleted later: the purchased content (snapshot) and the log are unchanged.
    @program.update_columns(status: "draft")
    @program.destroy!
    get "/api/my/training_logs", params: { exercise: "ベンチプレス" }
    assert_equal [ log["id"] ], response.parsed_body["logs"].map { |l| l["id"] }
    get "/api/my/training_logs", params: { exercise: "スクワット" }
    assert_empty response.parsed_body["logs"]
    get "/api/my/training_logs", params: { from: (Date.current + 1).iso8601 }
    assert_empty response.parsed_body["logs"]

    patch "/api/my/training_logs/#{log['id']}", headers: HEADERS, as: :json,
          params: { training_log: { note: "", exercises: [ { key: "d1e2", sets: [ { weight: 0, reps: 12 } ] } ] } }
    assert_response :ok
    assert_nil response.parsed_body["log"]["note"]
    assert_equal "ディップス", response.parsed_body["log"]["exercises"].first["name"]

    delete "/api/my/training_logs/#{log['id']}", headers: HEADERS
    assert_response :no_content
    assert_equal 0, TrainingLog.count
  end

  test "validation errors are keyed by field" do
    login_user(@user)
    post "/api/my/training_logs", headers: HEADERS, as: :json, params: { training_log: {
      program_access_id: @access.id, trained_on: (Date.current + 1).iso8601, note: "a" * 201,
      exercises: [ { key: "d1e1", sets: [ { weight: "-1", reps: "0" } ] }, { key: "zzz", sets: [] } ]
    } }
    assert_response :unprocessable_content
    errors = response.parsed_body["errors"]
    assert_equal %w[exercises exercises.0 exercises.1 note trained_on], errors.keys.sort
    assert_includes errors["exercises.1"], "この種目は購入したプログラムに含まれていません"
  end

  test "only own logs, only own recordable accesses" do
    theirs_access = DemoProgramAccess.grant!(user: @other, program: @program)
    theirs = @other.training_logs.build(demo_program_access: theirs_access, trained_on: Date.current)
    theirs.replace_exercises([ { key: "d1e1", sets: [ { weight: 1, reps: 1 } ] } ])
    theirs.save!

    login_user(@user)
    get "/api/my/training_logs"
    assert_empty response.parsed_body["logs"]
    get "/api/my/training_logs/#{theirs.id}"
    assert_response :not_found
    patch "/api/my/training_logs/#{theirs.id}", params: { training_log: { note: "x" } }, headers: HEADERS, as: :json
    assert_response :not_found
    delete "/api/my/training_logs/#{theirs.id}", headers: HEADERS
    assert_response :not_found
    assert TrainingLog.exists?(theirs.id)

    # Cannot record with another user's access.
    post "/api/my/training_logs", params: valid_params(access_id: theirs_access.id), headers: HEADERS, as: :json
    assert_response :forbidden

    # Revoked access: no new records and no edits; viewing and deleting own logs still work.
    post "/api/my/training_logs", params: valid_params, headers: HEADERS, as: :json
    mine = response.parsed_body["log"]["id"]
    @access.revoke!
    post "/api/my/training_logs", params: valid_params, headers: HEADERS, as: :json
    assert_response :forbidden
    patch "/api/my/training_logs/#{mine}", params: { training_log: { note: "x" } }, headers: HEADERS, as: :json
    assert_response :forbidden
    get "/api/my/training_logs/#{mine}"
    assert_equal false, response.parsed_body["log"]["program"]["recordable"]
    delete "/api/my/training_logs/#{mine}", headers: HEADERS
    assert_response :no_content
  end

  test "demo access is unusable outside development/test" do
    DemoProgramAccess.stub_environment(false) do
      assert_empty DemoProgramAccess.usable
      assert_not @access.recordable?
      assert_raises(ActiveRecord::RecordInvalid) { DemoProgramAccess.grant!(user: @other, program: @program) }
    end
  end

  private
    def login_user(user)
      post "/api/session", params: { email_address: user.email_address, password: "password" }, headers: HEADERS, as: :json
      assert_response :created
    end
end

class DemoProgramAccess
  # Test helper: pretend to be another environment (minitest 6 has no minitest/mock).
  def self.stub_environment(value)
    singleton_class.alias_method(:__orig_enabled_environment?, :enabled_environment?)
    define_singleton_method(:enabled_environment?) { value }
    yield
  ensure
    singleton_class.alias_method(:enabled_environment?, :__orig_enabled_environment?)
    singleton_class.remove_method(:__orig_enabled_environment?)
  end
end
