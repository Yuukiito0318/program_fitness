# レビュー（購入者が投稿。公開のプログラム詳細に表示。運営は理由を記録して削除＝論理削除）.
#
# - One demo order (demo_program_access) has at most one shown review: enforced by the partial unique index
#   (rows not deleted by the author and not removed by an operator).
# - "Hidden because the refund completed" is not stored: it is derived from the refund request state.
# - program_id: the program at purchase time (nullified if the program is deleted). Which version was bought
#   can be traced through the demo order's snapshot.
class CreateReviews < ActiveRecord::Migration[8.1]
  def change
    create_table :reviews do |t|
      t.references :demo_program_access, null: false, foreign_key: true
      t.references :program, foreign_key: { on_delete: :nullify }
      t.references :user, null: false, foreign_key: true
      t.integer :rating, null: false
      t.text :body, null: false
      t.datetime :edited_at
      t.datetime :deleted_by_author_at
      t.datetime :removed_at
      t.references :removed_by, foreign_key: { to_table: :admin_users }
      t.text :removal_reason
      t.timestamps
    end
    add_index :reviews, :demo_program_access_id, unique: true,
                                                 where: "deleted_by_author_at IS NULL AND removed_at IS NULL",
                                                 name: "index_reviews_one_shown_per_order"
    add_index :reviews, %i[program_id created_at]
  end
end
