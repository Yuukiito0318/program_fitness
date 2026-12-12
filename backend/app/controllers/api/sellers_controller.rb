# 販売者ページ（段階2 2-1）。公開・ログイン不要。
#
# GET /api/sellers/:public_id          プロフィール・販売中の商品・販売実績（販売中の商品数、レビューの星の平均と件数）
# GET /api/sellers/:public_id/reviews  販売中の商品に表示されているレビュー（新しい順・20件ずつ）
#
# - The URL holds users.public_id (random). No user id, email address, birth date, number of sales or sales amount
#   is ever returned.
# - 404 unless User#seller_page_visible? (something on sale, not withdrawn, not suspended).
module Api
  class SellersController < ApplicationController
    include PublicProgramJson
    include PublicReviewJson

    allow_unauthenticated_access only: %i[show reviews]
    # Not required, but if the user is logged in we show which programs they favorited.
    before_action :resume_session
    before_action :set_seller

    def show
      programs = programs_on_sale.includes(:user, days: :exercises).order(published_at: :desc, id: :desc).to_a
      favorited = favorited_program_ids(programs.map(&:id))
      render json: {
        seller: creator_json(@seller, with_bio: true).merge(public_id: @seller.public_id),
        stats: { programs_count: programs.size, reviews: review_summary_json(shown_reviews) },
        programs: programs.map { |p| public_program_card_json(p, favorited: favorited.include?(p.id)) }
      }
    end

    def reviews
      scope = shown_reviews
      total = scope.count
      page = [ params[:page].to_i, 1 ].max
      records = scope.includes(:user, :program).order(created_at: :desc, id: :desc)
                     .offset((page - 1) * Review::PER_PAGE).limit(Review::PER_PAGE)
      render json: {
        reviews: records.map { |r| public_review_json(r).merge(program: { id: r.program_id, title: r.program.title }) },
        total: total, page: page, per_page: Review::PER_PAGE, total_pages: (total.to_f / Review::PER_PAGE).ceil
      }
    end

    private
      def set_seller
        seller = User.find_by(public_id: params[:public_id].to_s)
        return @seller = seller if seller&.seller_page_visible?

        render json: { error: "販売者が見つかりません。" }, status: :not_found
      end

      def programs_on_sale
        @seller.programs.publicly_visible
      end

      def shown_reviews
        Review.visible.where(program_id: programs_on_sale.select(:id))
      end
  end
end
