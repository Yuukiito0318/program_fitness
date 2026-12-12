# Operator review management (レビュー管理).
#
# GET /api/admin/reviews      一覧・検索（20件ずつ。投稿日時の新しい順）
#   program        プログラム名（購入時点の内容から。部分一致）
#   author / seller  ニックネーム（部分一致。個人情報の閲覧権限がある運営者はメールアドレスも）— ユーザー管理と同じ基準
#   author_id      投稿者のユーザーID（完全一致。運営のユーザー詳細からの導線用）
#   program_id     プログラムID（完全一致。商品管理の詳細からの導線用）
#   rating         1〜5
#   status         visible / deleted_by_author / removed / hidden_refunded
#   posted_from / posted_to  投稿日（YYYY-MM-DD）
# GET /api/admin/reviews/:id  詳細（閲覧を操作履歴に記録）
#
# V8: every enabled operator may view and remove (no extra permission). Email addresses only with
# personal_info_access. Removal: Api::Admin::ReviewRemovalsController.
module Api
  module Admin
    class ReviewsController < BaseController
      before_action :set_review, only: :show
      before_action :require_csv_export_access!, only: :export

      def index
        reviews = filtered_reviews
        total = reviews.count
        page = [ params[:page].to_i, 1 ].max
        records = reviews.includes(:user, :removed_by, demo_program_access: %i[seller refund_request])
                         .order(created_at: :desc, id: :desc)
                         .offset((page - 1) * Review::PER_PAGE).limit(Review::PER_PAGE)
        render json: {
          reviews: records.map { |r| summary_json(r) },
          total: total, page: page, per_page: Review::PER_PAGE, total_pages: (total.to_f / Review::PER_PAGE).ceil
        }
      end

      # GET /api/admin/reviews/export  CSV出力（4-1）
      def export
        scope = filtered_reviews.includes(:user, demo_program_access: :seller).order(created_at: :desc, id: :desc)
        send_admin_csv(list: "reviews", scope: scope, columns: [
          { header: "レビューID", value: ->(r) { r.id } },
          { header: "状態", value: ->(r) { r.status_label } },
          { header: "評価（星）", value: ->(r) { r.rating } },
          { header: "本文", value: ->(r) { r.body } },
          { header: "プログラム名（購入時点）", value: ->(r) { r.demo_program_access.title } },
          { header: "投稿者ID", value: ->(r) { r.user&.id } },
          { header: "投稿者", value: ->(r) { csv_user_name(r.user) } },
          { header: "投稿者のメールアドレス", value: ->(r) { csv_user_email(r.user) }, personal: true },
          { header: "販売者ID", value: ->(r) { r.demo_program_access.seller&.id } },
          { header: "販売者", value: ->(r) { csv_user_name(r.demo_program_access.seller) } },
          { header: "販売者のメールアドレス", value: ->(r) { csv_user_email(r.demo_program_access.seller) }, personal: true },
          { header: "投稿日時", value: ->(r) { csv_time(r.created_at) } },
          { header: "編集日時", value: ->(r) { csv_time(r.edited_at) } }
        ])
      end

      def show
        audit!("view_review", @review, { personal_info: current_admin.personal_info_access? })
        render json: { review: detail_json(@review) }
      end

      private
        def set_review
          @review = Review.includes(:user, :removed_by, :program, demo_program_access: %i[seller refund_request]).find_by(id: params[:id])
          render json: { error: "レビューが見つかりません。" }, status: :not_found unless @review
        end

        def filtered_reviews
          scope = Review.with_status(params[:status])
          if (q = params[:program].to_s.strip.first(100)).present?
            scope = scope.where(demo_program_access_id: DemoProgramAccess.where(
              "demo_program_accesses.snapshot->>'title' ILIKE ?", "%#{DemoProgramAccess.sanitize_sql_like(q)}%"
            ).select(:id))
          end
          scope = scope.where(user_id: matching_user_ids(params[:author])) if params[:author].present?
          scope = scope.where(user_id: params[:author_id].to_i) if params[:author_id].present?
          scope = scope.where(program_id: params[:program_id].to_i) if params[:program_id].present?
          if params[:seller].present?
            scope = scope.where(demo_program_access_id: DemoProgramAccess.where(seller_id: matching_user_ids(params[:seller])).select(:id))
          end
          scope = scope.where(rating: params[:rating].to_i) if Review::RATING_RANGE.cover?(params[:rating].to_i)
          if (from = parse_date(params[:posted_from]))
            scope = scope.where(created_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:posted_to]))
            scope = scope.where(created_at: ..to.end_of_day)
          end
          scope
        end

        # Same rule as user management: nickname (partial); email (partial) only with personal_info_access.
        def matching_user_ids(raw)
          pattern = "%#{User.sanitize_sql_like(raw.to_s.strip.first(100))}%"
          users = if current_admin.personal_info_access?
            User.where("users.nickname ILIKE :p OR users.email_address ILIKE :p", p: pattern)
          else
            User.where("users.nickname ILIKE :p", p: pattern)
          end
          users.select(:id)
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def user_json(user)
          return nil unless user

          admin_user_ref(user) # F5: withdrawn / erased users are shown as such (BaseController)
        end

        def summary_json(review)
          access = review.demo_program_access
          {
            id: review.id,
            status: review.status,
            status_label: review.status_label,
            rating: review.rating,
            body: review.body,
            program_title: access.title,
            author: user_json(review.user),
            seller: user_json(access.seller),
            created_at: review.created_at.iso8601,
            edited_at: review.edited_at&.iso8601
          }
        end

        def detail_json(review)
          access = review.demo_program_access
          summary_json(review).merge(
            program_id: review.program_id,
            program_public: review.program&.published? || false,
            purchase_id: access.id,
            order_number: access.order_number,
            purchased_at: access.purchased_at.iso8601,
            refund_status_label: access.refund_request&.current_status_label,
            deleted_by_author_at: review.deleted_by_author_at&.iso8601,
            removed_at: review.removed_at&.iso8601,
            removed_by: review.removed_by&.name,
            removal_reason: review.removal_reason,
            removable: review.active?,
            personal_info_visible: current_admin.personal_info_access?
          )
        end
    end
  end
end
