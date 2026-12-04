# GET /api/programs/:program_id/reviews  公開中プログラムのレビュー（表示中のものだけ）と星の平均・件数
#
# No login required. Reviewers are shown by nickname only: no email address, user id or order number.
# Hidden: reviews deleted by the author, removed by an operator, or on refunded orders (V6).
# Order: newest first; 20 per page; average rounded to one decimal place (assumptions, see README).
module Api
  class ProgramReviewsController < ApplicationController
    allow_unauthenticated_access only: :index

    def index
      program = Program.publicly_visible.find_by(id: params[:program_id])
      return render json: { error: "プログラムが見つかりません。" }, status: :not_found unless program

      reviews = Review.visible.where(program_id: program.id)
      total = reviews.count
      average = reviews.average(:rating)
      page = [ params[:page].to_i, 1 ].max
      records = reviews.includes(:user).order(created_at: :desc, id: :desc)
                       .offset((page - 1) * Review::PER_PAGE).limit(Review::PER_PAGE)

      render json: {
        summary: { count: total, average: average && average.to_f.round(1) },
        reviews: records.map { |r| public_review_json(r) },
        total: total, page: page, per_page: Review::PER_PAGE, total_pages: (total.to_f / Review::PER_PAGE).ceil
      }
    end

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
  end
end
