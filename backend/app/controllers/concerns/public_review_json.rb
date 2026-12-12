# JSON shape of a publicly shown review (public program detail and seller page): the author by nickname only,
# no email address, user id or order number.
module PublicReviewJson
  private
    def public_review_json(review)
      {
        id: review.id,
        rating: review.rating,
        body: review.body,
        # W6: a withdrawn author's review stays (and counts in the average) as "退会したユーザー".
        nickname: review.user.display_nickname,
        author_withdrawn: review.user.withdrawn?,
        created_at: review.created_at.iso8601,
        edited: review.edited_at.present?,
        edited_at: review.edited_at&.iso8601
      }
    end

    # Star average (one decimal place; nil without reviews) and the number of reviews.
    def review_summary_json(reviews)
      average = reviews.average(:rating)
      { count: reviews.count, average: average && average.to_f.round(1) }
    end
end
