class CreateInquiries < ActiveRecord::Migration[8.1]
  # Inquiries from users and their handling by operators.
  # Records are append-only: messages, notes and events are never edited or deleted by the application.
  def change
    # Operator permission to reply / change status / assign / add notes (viewing is open to every operator).
    add_column :admin_users, :inquiry_management_access, :boolean, null: false, default: false

    create_table :inquiries do |t|
      t.references :user, null: false, foreign_key: true
      t.string :category, null: false
      t.string :subject, null: false
      t.string :status, null: false, default: "open"   # open 未対応 / in_progress 対応中 / resolved 対応済み
      t.references :assigned_admin, foreign_key: { to_table: :admin_users }   # 担当者
      t.date :expected_reply_on                                               # 回答予定日（対応中のとき任意）
      t.datetime :last_message_at, null: false

      t.timestamps
    end
    add_index :inquiries, [ :status, :created_at ]
    add_index :inquiries, [ :user_id, :created_at ]

    # The conversation: the user's inquiry text and operator replies.
    create_table :inquiry_messages do |t|
      t.references :inquiry, null: false, foreign_key: true
      t.string :sender_type, null: false              # user / admin
      t.references :admin_user, foreign_key: true     # set when sender_type = admin
      t.text :body, null: false
      t.datetime :created_at, null: false
    end

    # Operator-only notes. Never shown to users or included in emails.
    create_table :inquiry_notes do |t|
      t.references :inquiry, null: false, foreign_key: true
      t.references :admin_user, null: false, foreign_key: true
      t.text :body, null: false
      t.datetime :created_at, null: false
    end

    # History of everything that happened to an inquiry (created / replied / status / assignment / note).
    create_table :inquiry_events do |t|
      t.references :inquiry, null: false, foreign_key: true
      t.string :actor_type, null: false               # user / admin
      t.bigint :actor_id, null: false
      t.string :action, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :inquiry_events, [ :inquiry_id, :created_at ]
  end
end
