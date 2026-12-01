# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_01_000400) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "account_suspensions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "suspended_by_id", null: false
    t.text "internal_note"
    t.datetime "starts_at", null: false
    t.datetime "ends_at"
    t.datetime "lifted_at"
    t.bigint "lifted_by_id"
    t.text "lift_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "user_reason"
    t.index ["lifted_by_id"], name: "index_account_suspensions_on_lifted_by_id"
    t.index ["suspended_by_id"], name: "index_account_suspensions_on_suspended_by_id"
    t.index ["user_id", "lifted_at"], name: "index_account_suspensions_on_user_id_and_lifted_at"
    t.index ["user_id"], name: "index_account_suspensions_on_user_id"
  end

  create_table "admin_audit_logs", force: :cascade do |t|
    t.bigint "admin_user_id", null: false
    t.string "action", null: false
    t.string "target_type"
    t.bigint "target_id"
    t.jsonb "metadata", default: {}, null: false
    t.string "ip_address"
    t.datetime "created_at", null: false
    t.index ["admin_user_id"], name: "index_admin_audit_logs_on_admin_user_id"
    t.index ["created_at"], name: "index_admin_audit_logs_on_created_at"
    t.index ["target_type", "target_id", "created_at"], name: "idx_on_target_type_target_id_created_at_2f2b396b88"
  end

  create_table "admin_sessions", force: :cascade do |t|
    t.bigint "admin_user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["admin_user_id"], name: "index_admin_sessions_on_admin_user_id"
  end

  create_table "admin_users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "name", null: false
    t.boolean "personal_info_access", default: false, null: false
    t.datetime "disabled_at"
    t.datetime "last_login_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "user_management_access", default: false, null: false
    t.boolean "news_management_access", default: false, null: false
    t.boolean "inquiry_management_access", default: false, null: false
    t.boolean "refund_view_access", default: false, null: false
    t.boolean "refund_decision_access", default: false, null: false
    t.index ["email_address"], name: "index_admin_users_on_email_address", unique: true
  end

  create_table "demo_program_accesses", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "program_id"
    t.jsonb "snapshot", null: false
    t.datetime "granted_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "order_number", null: false
    t.integer "price"
    t.string "payment_method", null: false
    t.datetime "purchased_at", null: false
    t.bigint "seller_id"
    t.index ["order_number"], name: "index_demo_program_accesses_on_order_number", unique: true
    t.index ["program_id"], name: "index_demo_program_accesses_on_program_id"
    t.index ["seller_id"], name: "index_demo_program_accesses_on_seller_id"
    t.index ["user_id", "program_id"], name: "index_demo_program_accesses_active_unique", unique: true, where: "(revoked_at IS NULL)"
    t.index ["user_id"], name: "index_demo_program_accesses_on_user_id"
  end

  create_table "favorites", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "program_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["program_id"], name: "index_favorites_on_program_id"
    t.index ["user_id", "program_id"], name: "index_favorites_on_user_id_and_program_id", unique: true
    t.index ["user_id"], name: "index_favorites_on_user_id"
  end

  create_table "inquiries", force: :cascade do |t|
    t.bigint "user_id"
    t.string "category", null: false
    t.string "subject", null: false
    t.string "status", default: "open", null: false
    t.bigint "assigned_admin_id"
    t.date "expected_reply_on"
    t.datetime "last_message_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source", default: "member", null: false
    t.string "contact_name"
    t.string "contact_email"
    t.bigint "matched_user_id"
    t.index ["assigned_admin_id"], name: "index_inquiries_on_assigned_admin_id"
    t.index ["matched_user_id"], name: "index_inquiries_on_matched_user_id"
    t.index ["status", "created_at"], name: "index_inquiries_on_status_and_created_at"
    t.index ["user_id", "created_at"], name: "index_inquiries_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_inquiries_on_user_id"
  end

  create_table "inquiry_events", force: :cascade do |t|
    t.bigint "inquiry_id", null: false
    t.string "actor_type", null: false
    t.bigint "actor_id"
    t.string "action", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["inquiry_id", "created_at"], name: "index_inquiry_events_on_inquiry_id_and_created_at"
    t.index ["inquiry_id"], name: "index_inquiry_events_on_inquiry_id"
  end

  create_table "inquiry_messages", force: :cascade do |t|
    t.bigint "inquiry_id", null: false
    t.string "sender_type", null: false
    t.bigint "admin_user_id"
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.index ["admin_user_id"], name: "index_inquiry_messages_on_admin_user_id"
    t.index ["inquiry_id"], name: "index_inquiry_messages_on_inquiry_id"
  end

  create_table "inquiry_notes", force: :cascade do |t|
    t.bigint "inquiry_id", null: false
    t.bigint "admin_user_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.index ["admin_user_id"], name: "index_inquiry_notes_on_admin_user_id"
    t.index ["inquiry_id"], name: "index_inquiry_notes_on_inquiry_id"
  end

  create_table "news_articles", force: :cascade do |t|
    t.string "title", null: false
    t.text "body", null: false
    t.string "category", null: false
    t.string "status", default: "draft", null: false
    t.datetime "published_at"
    t.bigint "created_by_id", null: false
    t.bigint "updated_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "content_updated_at"
    t.index ["created_by_id"], name: "index_news_articles_on_created_by_id"
    t.index ["status", "published_at"], name: "index_news_articles_on_status_and_published_at"
    t.index ["updated_by_id"], name: "index_news_articles_on_updated_by_id"
  end

  create_table "program_days", force: :cascade do |t|
    t.bigint "program_id", null: false
    t.integer "position", null: false
    t.string "name", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["program_id", "position"], name: "index_program_days_on_program_id_and_position"
    t.index ["program_id"], name: "index_program_days_on_program_id"
  end

  create_table "program_exercises", force: :cascade do |t|
    t.bigint "program_day_id", null: false
    t.integer "position", null: false
    t.string "name", null: false
    t.integer "sets"
    t.string "reps"
    t.string "weight"
    t.string "rest"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["program_day_id", "position"], name: "index_program_exercises_on_program_day_id_and_position"
    t.index ["program_day_id"], name: "index_program_exercises_on_program_day_id"
  end

  create_table "program_status_events", force: :cascade do |t|
    t.bigint "program_id", null: false
    t.string "actor_type", null: false
    t.bigint "user_id"
    t.string "from_status", null: false
    t.string "to_status", null: false
    t.datetime "created_at", null: false
    t.bigint "admin_user_id"
    t.text "reason"
    t.index ["admin_user_id"], name: "index_program_status_events_on_admin_user_id"
    t.index ["program_id", "created_at"], name: "index_program_status_events_on_program_id_and_created_at"
    t.index ["program_id"], name: "index_program_status_events_on_program_id"
    t.index ["user_id"], name: "index_program_status_events_on_user_id"
  end

  create_table "programs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "status", default: "draft", null: false
    t.string "title", null: false
    t.text "description"
    t.text "target_audience"
    t.text "equipment"
    t.string "category"
    t.integer "duration_value"
    t.string "duration_unit"
    t.string "split_method"
    t.integer "price"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "published_at"
    t.index ["status", "published_at"], name: "index_programs_on_status_and_published_at"
    t.index ["user_id", "updated_at"], name: "index_programs_on_user_id_and_updated_at"
    t.index ["user_id"], name: "index_programs_on_user_id"
  end

  create_table "refund_events", force: :cascade do |t|
    t.bigint "refund_request_id", null: false
    t.string "actor_type", null: false
    t.bigint "actor_id"
    t.string "action", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["refund_request_id", "created_at"], name: "index_refund_events_on_refund_request_id_and_created_at"
    t.index ["refund_request_id"], name: "index_refund_events_on_refund_request_id"
  end

  create_table "refund_requests", force: :cascade do |t|
    t.bigint "demo_program_access_id", null: false
    t.bigint "buyer_id", null: false
    t.bigint "seller_id"
    t.string "status", null: false
    t.text "reason", null: false
    t.datetime "requested_at", null: false
    t.datetime "seller_deadline_at", null: false
    t.boolean "exception", default: false, null: false
    t.text "exception_reason"
    t.bigint "exception_by_id"
    t.text "seller_opinion"
    t.datetime "seller_responded_at"
    t.string "decision"
    t.text "decision_reason"
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.datetime "refunded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["buyer_id"], name: "index_refund_requests_on_buyer_id"
    t.index ["decided_by_id"], name: "index_refund_requests_on_decided_by_id"
    t.index ["demo_program_access_id"], name: "index_refund_requests_on_demo_program_access_id", unique: true
    t.index ["exception_by_id"], name: "index_refund_requests_on_exception_by_id"
    t.index ["requested_at"], name: "index_refund_requests_on_requested_at"
    t.index ["seller_id"], name: "index_refund_requests_on_seller_id"
    t.index ["status", "requested_at"], name: "index_refund_requests_on_status_and_requested_at"
  end

  create_table "report_events", force: :cascade do |t|
    t.bigint "report_id", null: false
    t.bigint "admin_user_id", null: false
    t.string "from_status", null: false
    t.string "to_status", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.index ["admin_user_id"], name: "index_report_events_on_admin_user_id"
    t.index ["report_id"], name: "index_report_events_on_report_id"
  end

  create_table "reports", force: :cascade do |t|
    t.bigint "reporter_id", null: false
    t.string "target_kind", null: false
    t.string "target_key", null: false
    t.string "context"
    t.bigint "program_id"
    t.bigint "review_id"
    t.bigint "reported_user_id", null: false
    t.string "reason_category", null: false
    t.text "detail", null: false
    t.string "source_url"
    t.string "status", default: "open", null: false
    t.jsonb "snapshot", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["program_id"], name: "index_reports_on_program_id"
    t.index ["reported_user_id"], name: "index_reports_on_reported_user_id"
    t.index ["reporter_id", "target_key"], name: "index_reports_one_active_per_reporter_and_target", unique: true, where: "((status)::text = ANY ((ARRAY['open'::character varying, 'in_progress'::character varying])::text[]))"
    t.index ["reporter_id"], name: "index_reports_on_reporter_id"
    t.index ["review_id"], name: "index_reports_on_review_id"
    t.index ["status", "created_at"], name: "index_reports_on_status_and_created_at"
    t.index ["target_key"], name: "index_reports_on_target_key"
  end

  create_table "reviews", force: :cascade do |t|
    t.bigint "demo_program_access_id", null: false
    t.bigint "program_id"
    t.bigint "user_id", null: false
    t.integer "rating", null: false
    t.text "body", null: false
    t.datetime "edited_at"
    t.datetime "deleted_by_author_at"
    t.datetime "removed_at"
    t.bigint "removed_by_id"
    t.text "removal_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["demo_program_access_id"], name: "index_reviews_on_demo_program_access_id"
    t.index ["demo_program_access_id"], name: "index_reviews_one_shown_per_order", unique: true, where: "((deleted_by_author_at IS NULL) AND (removed_at IS NULL))"
    t.index ["program_id", "created_at"], name: "index_reviews_on_program_id_and_created_at"
    t.index ["program_id"], name: "index_reviews_on_program_id"
    t.index ["removed_by_id"], name: "index_reviews_on_removed_by_id"
    t.index ["user_id"], name: "index_reviews_on_user_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "training_log_exercises", force: :cascade do |t|
    t.bigint "training_log_id", null: false
    t.integer "position", null: false
    t.string "exercise_key", null: false
    t.string "exercise_name", null: false
    t.jsonb "sets", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exercise_name"], name: "index_training_log_exercises_on_exercise_name"
    t.index ["training_log_id"], name: "index_training_log_exercises_on_training_log_id"
  end

  create_table "training_logs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "demo_program_access_id", null: false
    t.date "trained_on", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["demo_program_access_id"], name: "index_training_logs_on_demo_program_access_id"
    t.index ["user_id", "trained_on"], name: "index_training_logs_on_user_id_and_trained_on"
    t.index ["user_id"], name: "index_training_logs_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "email_verified_at"
    t.string "nickname"
    t.text "bio"
    t.date "birth_date", null: false
    t.date "training_started_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "identity_verified_demo_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "account_suspensions", "admin_users", column: "lifted_by_id"
  add_foreign_key "account_suspensions", "admin_users", column: "suspended_by_id"
  add_foreign_key "account_suspensions", "users"
  add_foreign_key "admin_audit_logs", "admin_users"
  add_foreign_key "admin_sessions", "admin_users", on_delete: :cascade
  add_foreign_key "demo_program_accesses", "programs", on_delete: :nullify
  add_foreign_key "demo_program_accesses", "users", column: "seller_id", on_delete: :nullify
  add_foreign_key "demo_program_accesses", "users", on_delete: :cascade
  add_foreign_key "favorites", "programs", on_delete: :cascade
  add_foreign_key "favorites", "users", on_delete: :cascade
  add_foreign_key "inquiries", "admin_users", column: "assigned_admin_id"
  add_foreign_key "inquiries", "users"
  add_foreign_key "inquiries", "users", column: "matched_user_id"
  add_foreign_key "inquiry_events", "inquiries"
  add_foreign_key "inquiry_messages", "admin_users"
  add_foreign_key "inquiry_messages", "inquiries"
  add_foreign_key "inquiry_notes", "admin_users"
  add_foreign_key "inquiry_notes", "inquiries"
  add_foreign_key "news_articles", "admin_users", column: "created_by_id"
  add_foreign_key "news_articles", "admin_users", column: "updated_by_id"
  add_foreign_key "program_days", "programs", on_delete: :cascade
  add_foreign_key "program_exercises", "program_days", on_delete: :cascade
  add_foreign_key "program_status_events", "admin_users"
  add_foreign_key "program_status_events", "programs", on_delete: :cascade
  add_foreign_key "program_status_events", "users", on_delete: :nullify
  add_foreign_key "programs", "users"
  add_foreign_key "refund_events", "refund_requests"
  add_foreign_key "refund_requests", "admin_users", column: "decided_by_id"
  add_foreign_key "refund_requests", "admin_users", column: "exception_by_id"
  add_foreign_key "refund_requests", "demo_program_accesses"
  add_foreign_key "refund_requests", "users", column: "buyer_id"
  add_foreign_key "refund_requests", "users", column: "seller_id", on_delete: :nullify
  add_foreign_key "report_events", "admin_users"
  add_foreign_key "report_events", "reports"
  add_foreign_key "reports", "programs", on_delete: :nullify
  add_foreign_key "reports", "reviews", on_delete: :nullify
  add_foreign_key "reports", "users", column: "reported_user_id"
  add_foreign_key "reports", "users", column: "reporter_id"
  add_foreign_key "reviews", "admin_users", column: "removed_by_id"
  add_foreign_key "reviews", "demo_program_accesses"
  add_foreign_key "reviews", "programs", on_delete: :nullify
  add_foreign_key "reviews", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "training_log_exercises", "training_logs", on_delete: :cascade
  add_foreign_key "training_logs", "demo_program_accesses"
  add_foreign_key "training_logs", "users", on_delete: :cascade
end
