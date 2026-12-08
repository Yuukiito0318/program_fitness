# 段階1
# - 1-1 メールアドレスの変更: unconfirmed_email (the new address until the link is opened) and email_change_sent_at
#   (the confirmation link is a signed token tied to both, so a new request invalidates the previous link).
# - public_id: a random, unguessable id for public URLs (profile image now, the seller page in 段階2). Never the
#   sequential user id. Existing users get one here.
class AddEmailChangeAndPublicIdToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :unconfirmed_email, :string
    add_column :users, :email_change_sent_at, :datetime
    add_column :users, :public_id, :string

    select_values("SELECT id FROM users").each do |id|
      execute "UPDATE users SET public_id = #{connection.quote(SecureRandom.alphanumeric(16).downcase)} WHERE id = #{id.to_i}"
    end
    change_column_null :users, :public_id, false
    add_index :users, :public_id, unique: true
  end

  def down
    remove_index :users, :public_id
    remove_column :users, :public_id
    remove_column :users, :email_change_sent_at
    remove_column :users, :unconfirmed_email
  end
end
