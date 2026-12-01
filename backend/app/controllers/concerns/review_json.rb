# JSON for reviews.
# - Public / author views never include email addresses or order numbers.
# - Posting state: whether a new review can be posted, the reason if not, and the posting date (V1).
module ReviewJson
  extend ActiveSupport::Concern

  private
    def own_review_json(review)
      {
        id: review.id,
        rating: review.rating,
        body: review.body,
        created_at: review.created_at.iso8601,
        edited: review.edited_at.present?,
        edited_at: review.edited_at&.iso8601,
        status: review.status
      }
    end

    def review_state_json(access, now = Time.current)
      state = Review.posting_state(access, now)
      review = access.reviews.active.first
      edit_block = review && Review.blocked_by_access(access)
      {
        can_post: state[:ok],
        code: state[:code],
        message: state[:message],
        available_at: state[:available_at].iso8601,
        available_on: state[:available_at].to_date.iso8601,
        review: review && own_review_json(review),
        can_edit: review.present? && edit_block.nil?,
        edit_blocked_message: edit_block&.dig(:message),
        # V5: the author may delete even during a refund review.
        can_delete: review.present?
      }
    end
end
