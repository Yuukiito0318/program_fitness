# 本人確認（デモ）: only the time a user pressed "本人確認を完了したことにする（デモ）" in development / test.
# No identity documents, images, numbers or other personal data are stored. Ignored and not writable
# outside development / test (User#identity_verified?, User validation, 404 API).
class AddIdentityVerifiedDemoAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :identity_verified_demo_at, :datetime
  end
end
