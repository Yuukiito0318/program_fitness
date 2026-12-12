# Operator product management (商品管理): search and view programs on sale / suspended / suspended by an operator.
# Drafts are never listed (including programs returned to draft after a sale).
#
# GET /api/admin/programs      一覧・検索（20件ずつ。登録日時の新しい順）
#   q              プログラム名（部分一致）
#   seller         販売者：ニックネーム（部分一致）・ユーザーID（"12" / "#12"）。個人情報の閲覧権限がある運営者はメールアドレスも
#   seller_id      販売者のユーザーID（完全一致。運営のユーザー詳細からの導線用）
#   price_min / price_max  価格（円）
#   status         published / suspended / admin_hidden / admin_suspended / admin_ended
#   genre          training / diet / health（ジャンル。ダイエット・健康系 D1）
#   created_from / created_to    登録日（YYYY-MM-DD）
#   published_from / published_to  販売開始日（YYYY-MM-DD）
#   page
# GET /api/admin/programs/:id  詳細（現在の内容・販売者・購入者の数・状態の履歴）。閲覧を操作履歴に記録
#
# M8: every enabled operator may view and suspend / release (no extra permission). Seller emails only with
# personal_info_access. Suspension / release: Api::Admin::ProgramSuspensionsController.
module Api
  module Admin
    class ProgramsController < BaseController
      PER_PAGE = 20

      before_action :require_csv_export_access!, only: :export

      def index
        programs = filtered_programs
        total = programs.count
        page = [ params[:page].to_i, 1 ].max
        records = programs.includes(:user).order(created_at: :desc, id: :desc)
                          .offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
        buyers = DemoProgramAccess.where(program_id: records.map(&:id)).group(:program_id).count
        render json: {
          programs: records.map { |p| summary_json(p, buyers[p.id].to_i) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      # GET /api/admin/programs/export  CSV出力（4-1）
      def export
        scope = filtered_programs.includes(:user).order(created_at: :desc, id: :desc)
        buyers = DemoProgramAccess.where(program_id: scope.select(:id)).group(:program_id).count
        send_admin_csv(list: "programs", scope: scope, columns: [
          { header: "プログラムID", value: ->(p) { p.id } },
          { header: "プログラム名", value: ->(p) { p.title } },
          { header: "状態", value: ->(p) { p.status_label } },
          { header: "販売価格（円）", value: ->(p) { p.price } },
          { header: "ジャンル", value: ->(p) { p.genre_label } },
          { header: "区分", value: ->(p) { Program::CATEGORIES[p.category] } },
          { header: "販売者ID", value: ->(r) { r.user&.id } },
          { header: "販売者", value: ->(r) { csv_user_name(r.user) } },
          { header: "販売者のメールアドレス", value: ->(r) { csv_user_email(r.user) }, personal: true },
          { header: "購入者数", value: ->(p) { buyers[p.id].to_i } },
          { header: "登録日時", value: ->(p) { csv_time(p.created_at) } },
          { header: "販売開始日時", value: ->(p) { csv_time(p.published_at) } }
        ])
      end

      def show
        program = Program.where(status: Program::ADMIN_LISTED_STATUSES)
                         .includes(:user, days: :exercises, status_events: %i[user admin_user]).find_by(id: params[:id])
        return render json: { error: "プログラムが見つかりません。" }, status: :not_found unless program

        audit!("view_program", program, { personal_info: current_admin.personal_info_access? })
        render json: { program: detail_json(program) }
      end

      private
        def filtered_programs
          scope = Program.where(status: Program::ADMIN_LISTED_STATUSES)
          scope = scope.where(status: params[:status]) if Program::ADMIN_LISTED_STATUSES.include?(params[:status])
          scope = scope.where(genre: params[:genre]) if Program::GENRES.key?(params[:genre])
          if (q = params[:q].to_s.strip.first(100)).present?
            scope = scope.where("programs.title ILIKE ?", "%#{Program.sanitize_sql_like(q)}%")
          end
          scope = scope.where(user_id: matching_user_ids(params[:seller])) if params[:seller].present?
          scope = scope.where(user_id: params[:seller_id].to_i) if params[:seller_id].present?
          if (min = integer_param(:price_min))
            scope = scope.where(price: min..)
          end
          if (max = integer_param(:price_max))
            scope = scope.where(price: ..max)
          end
          if (from = parse_date(params[:created_from]))
            scope = scope.where(created_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:created_to]))
            scope = scope.where(created_at: ..to.end_of_day)
          end
          if (from = parse_date(params[:published_from]))
            scope = scope.where(published_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:published_to]))
            scope = scope.where(published_at: ..to.end_of_day)
          end
          scope
        end

        # Same rule as user management: nickname (partial), user ID ("12" / "#12"), email only with personal_info_access.
        def matching_user_ids(raw)
          q = raw.to_s.strip.first(100)
          conditions = [ "users.nickname ILIKE :p" ]
          conditions << "users.email_address ILIKE :p" if current_admin.personal_info_access?
          id = q[/\A#?(\d+)\z/, 1]&.to_i
          conditions << "users.id = :id" if id
          User.where(conditions.join(" OR "), p: "%#{User.sanitize_sql_like(q)}%", id: id).select(:id)
        end

        def integer_param(key)
          raw = params[key].to_s.strip
          raw.to_i if raw.match?(/\A\d{1,7}\z/)
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def user_json(user)
          admin_user_ref(user) # F5: withdrawn / erased users are shown as such (BaseController)
        end

        def summary_json(program, buyers_count)
          {
            id: program.id,
            title: program.title,
            status: program.status,
            status_label: program.status_label,
            price: program.price,
            genre: program.genre,
            genre_label: program.genre_label,
            category: program.category,
            seller: user_json(program.user),
            buyers_count: buyers_count,
            created_at: program.created_at.iso8601,
            published_at: program.published_at&.iso8601
          }
        end

        def detail_json(program)
          summary_json(program, program.buyers_count).merge(
            description: program.description,
            target_audience: program.target_audience,
            equipment: program.equipment,
            duration_value: program.duration_value,
            duration_unit: program.duration_unit,
            split_method: program.split_method,
            days: program.days.map do |day|
              { name: day.name, note: day.note, meal_note: day.meal_note,
                exercises: day.exercises.map do |ex|
                  ex.slice(:name, :sets, :reps, :weight, :rest, :note, :duration_minutes).merge("distance_km" => ex.distance_km&.to_f)
                end }
            end,
            can_suspend: program.published? || program.suspended?,
            # 4-4: 非公開・販売停止 can be released; 公開終了 never
            can_unsuspend: program.admin_hidden? || program.admin_suspended?,
            restriction: program.admin_restriction_kind,
            restrictions: Program::ADMIN_RESTRICTIONS.map { |k, r| { kind: k, label: r[:label], buyers_can_view: r[:buyers_can_view], releasable: r[:releasable] } },
            history: program.status_events.map do |e|
              actor = case e.actor_type
              when "admin" then "運営：#{e.admin_user&.name}"
              when "dev_command" then "開発用コマンド"
              else "販売者"
              end
              { from: e.from_status, to: e.to_status, actor: actor, reason: e.reason, created_at: e.created_at.iso8601 }
            end,
            personal_info_visible: current_admin.personal_info_access?
          )
        end
    end
  end
end
