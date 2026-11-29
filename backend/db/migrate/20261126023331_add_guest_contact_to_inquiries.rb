class AddGuestContactToInquiries < ActiveRecord::Migration[8.1]
  # Policy 8: a contact form that works without logging in (e.g. for suspended users).
  # Guest inquiries have no user_id; replies go to contact_email.
  # matched_user_id is for operators only (never shown on the user side or in responses).
  def change
    add_column :inquiries, :source, :string, null: false, default: "member"   # member / guest
    add_column :inquiries, :contact_name, :string
    add_column :inquiries, :contact_email, :string
    add_reference :inquiries, :matched_user, foreign_key: { to_table: :users }
    change_column_null :inquiries, :user_id, true

    # Guest events have no actor id.
    change_column_null :inquiry_events, :actor_id, true
  end
end
