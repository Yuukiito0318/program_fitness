# GET /api/admin/users      ユーザー一覧・検索（20件ずつ）
#   q          ニックネーム（個人情報の閲覧権限がある運営者はメールアドレスも）で部分一致、またはユーザーID（"12" / "#12"）
#   status     active（利用中）/ suspended（停止中）/ withdrawn（退会済み。保存期間中と個人情報削除済みの両方）
#   registered_from / registered_to  登録日（YYYY-MM-DD）
#   age_check  met / not_met：年齢確認の状態（販売者条件の自己申告＝18歳以上・トレーニング歴3年以上を満たすか。4-3）
#   identity   verified / unverified：本人確認（デモ）が済んでいるか（4-3）
#   training_years_min / training_years_max  トレーニング歴（年。開始年月から数えた満年数。4-3）
#   page
# GET /api/admin/users/:id  ユーザー詳細（閲覧を操作履歴に記録）
#
# Never returned: password digest, session data. Email address and birth date are returned only to
# operators with personal_info_access (spec: 個人情報を閲覧できる管理者を限定する).
module Api
  module Admin
    class UsersController < BaseController
      PER_PAGE = 20

      before_action :require_csv_export_access!, only: :export

      def index
        users = filtered_users
        total = users.count
        page = [ params[:page].to_i, 1 ].max
        records = users.offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
        suspended_ids = AccountSuspension.in_effect.where(user_id: records.map(&:id)).pluck(:user_id).to_set

        render json: {
          users: records.map { |u| user_row_json(u, suspended: suspended_ids.include?(u.id)) },
          total: total,
          page: page,
          per_page: PER_PAGE,
          total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      # GET /api/admin/users/export  CSV出力（4-1。今の検索の条件のまま）
      def export
        send_admin_csv(list: "users", scope: filtered_users, columns: [
          { header: "ユーザーID", value: ->(u) { u.id } },
          { header: "ニックネーム", value: ->(u) { csv_user_name(u) } },
          { header: "アカウント状態", value: ->(u) { USER_STATUS_LABELS[user_status(u, suspended: csv_suspended_ids.include?(u.id))] } },
          { header: "登録日時", value: ->(u) { csv_time(u.created_at) } },
          { header: "メールアドレスの確認", value: ->(u) { u.personal_data_erased? ? nil : csv_yes(u.email_verified?) } },
          { header: "トレーニング歴（年）", value: ->(u) { u.training_years } },
          { header: "販売者条件（年齢・トレーニング歴の自己申告）", value: ->(u) { u.personal_data_erased? ? nil : csv_yes(u.seller_requirements[:self_declared_requirements_met]) } },
          { header: "本人確認（デモ）", value: ->(u) { u.personal_data_erased? ? nil : csv_yes(u.identity_verified?) } },
          { header: "退会日時", value: ->(u) { csv_time(u.withdrawn_at) } },
          { header: "メールアドレス", value: ->(u) { csv_user_email(u) }, personal: true },
          { header: "生年月日", value: ->(u) { u.birth_date&.iso8601 }, personal: true }
        ])
      end

      def show
        user = User.find_by(id: params[:id])
        return render json: { error: "ユーザーが見つかりません。" }, status: :not_found unless user

        audit!("view_user", user, { personal_info: current_admin.personal_info_access? })
        render json: { user: user_detail_json(user) }
      end

      USER_STATUS_LABELS = { "active" => "利用中", "suspended" => "停止中", "withdrawn" => "退会済み",
                             "erased" => "退会済み（個人情報削除済み）" }.freeze

      private
        def filtered_users
          users = User.order(created_at: :desc, id: :desc)
          if (q = params[:q].to_s.strip.first(100)).present?
            pattern = "%#{User.sanitize_sql_like(q)}%"
            conditions = [ "users.nickname ILIKE :p" ]
            conditions << "users.email_address ILIKE :p" if current_admin.personal_info_access?
            # User ID ("12" or "#12"), the same as the refund review list. Not personal information.
            id = q[/\A#?(\d+)\z/, 1]&.to_i
            conditions << "users.id = :id" if id
            users = users.where(conditions.join(" OR "), p: pattern, id: id)
          end
          # A withdrawn user counts as withdrawn (not suspended / active) even if a suspension is still in effect.
          users = users.suspended.not_withdrawn if params[:status] == "suspended"
          users = users.not_suspended.not_withdrawn if params[:status] == "active"
          users = users.withdrawn if params[:status] == "withdrawn"
          if (from = parse_date(params[:registered_from]))
            users = users.where(created_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:registered_to]))
            users = users.where(created_at: ..to.end_of_day)
          end
          filter_by_requirements(users)
        end

        # 4-3: the same rules as User#seller_requirements / #training_years, as conditions on the dates.
        # Users without a birth date / training start month never meet them (and have no training years).
        def filter_by_requirements(users)
          today = Date.current
          met = User.where(birth_date: ..(today << (User::SELLER_MIN_AGE * 12)))
                    .where(training_started_on: ..(today.beginning_of_month << (User::SELLER_MIN_TRAINING_YEARS * 12)))
          users = users.where(id: met.select(:id)) if params[:age_check] == "met"
          users = users.where.not(id: met.select(:id)) if params[:age_check] == "not_met"
          users = users.where.not(identity_verified_demo_at: nil) if params[:identity] == "verified"
          users = users.where(identity_verified_demo_at: nil) if params[:identity] == "unverified"
          month = today.beginning_of_month
          if (min = years_param(:training_years_min))
            users = users.where(training_started_on: ..(month << (min * 12)))
          end
          if (max = years_param(:training_years_max))
            users = users.where("users.training_started_on > ?", month << ((max + 1) * 12))
          end
          users
        end

        def years_param(key)
          raw = params[key].to_s.strip
          raw.to_i if raw.match?(/\A\d{1,2}\z/)
        end

        def csv_suspended_ids
          @csv_suspended_ids ||= AccountSuspension.in_effect.pluck(:user_id).to_set
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        # status: active / suspended / withdrawn（退会済み・保存期間中）/ erased（退会済み・個人情報削除済み）
        def user_status(user, suspended:)
          return "erased" if user.personal_data_erased?
          return "withdrawn" if user.withdrawn?

          suspended ? "suspended" : "active"
        end

        def user_row_json(user, suspended:)
          row = {
            id: user.id,
            # F5: the status badge shows 退会済み; after erasure the name itself says so too
            nickname: user.personal_data_erased? ? User::ERASED_DISPLAY_NAME : user.nickname,
            withdrawn: user.withdrawn?,
            personal_data_erased: user.personal_data_erased?,
            registered_at: user.created_at.iso8601,
            email_verified: user.email_verified?,
            training_years: user.training_years,
            seller_requirements_met: user.seller_requirements[:self_declared_requirements_met],
            status: user_status(user, suspended: suspended),
            withdrawn_at: user.withdrawn_at&.iso8601
          }
          # The erased address is a placeholder, not personal information: not shown.
          if current_admin.personal_info_access?
            row[:email_address] = user.personal_data_erased? ? nil : user.email_address
          end
          row
        end

        # 退会の記録（W10）: when, by whom, the operator's reason, and when the personal data is / was erased (W7, W8).
        def withdrawal_json(user)
          return nil unless user.withdrawn?

          {
            withdrawn_at: user.withdrawn_at.iso8601,
            kind: user.withdrawal_kind,
            kind_label: User::WITHDRAWAL_KINDS[user.withdrawal_kind],
            reason: user.withdrawal_reason,
            withdrawn_by: user.withdrawn_by&.name,
            personal_data_erasable_at: user.personal_data_erasable_at.iso8601,
            personal_data_erased_at: user.personal_data_erased_at&.iso8601
          }
        end

        def user_detail_json(user)
          active = user.active_suspension
          withdrawal = UserWithdrawal.new(user)
          detail = user_row_json(user, suspended: active.present?).merge(
            withdrawal: withdrawal_json(user),
            # W3 / W10: reasons the operator cannot withdraw the user now (empty when it can be done)
            withdrawal_blockers: user.withdrawn? ? [] : withdrawal.blockers,
            bio: user.bio,
            training_started_on: user.training_started_on&.strftime("%Y-%m"),
            seller_requirements: user.seller_requirements,
            programs: {
              total: user.programs.count,
              published: user.programs.published.count,
              suspended: user.programs.suspended.count,
              admin_hidden: user.programs.admin_hidden.count,
              admin_suspended: user.programs.admin_suspended.count,
              admin_ended: user.programs.admin_ended.count,
              draft: user.programs.draft.count
            },
            reports: reports_summary(user),
            # 4-3: which items the user changed and when (never the values)
            change_history: user.change_events.limit(100).map do |e|
              { fields: e.fields, labels: e.field_labels, changed_at: e.created_at.iso8601 }
            end,
            active_suspension: active && suspension_json(active),
            suspensions: user.account_suspensions.includes(:suspended_by, :lifted_by).map { |s| suspension_json(s) }
          )
          if current_admin.personal_info_access?
            detail[:birth_date] = user.birth_date&.iso8601
            detail[:age] = user.age
          end
          detail[:personal_info_visible] = current_admin.personal_info_access?
          detail[:can_manage] = current_admin.user_management_access?
          detail
        end

        # 通報状況（spec: ユーザー管理で通報状況を確認する）: reports about the user, their programs and their
        # reviews (total / open), and how many reports the user has made.
        def reports_summary(user)
          received = Report.where(reported_user_id: user.id)
          counts = received.group(:target_kind).count
          open_counts = received.open.group(:target_kind).count
          about = ->(kind) { { total: counts[kind].to_i, open: open_counts[kind].to_i } }
          { about_user: about.call("user"), about_programs: about.call("program"), about_reviews: about.call("review"),
            submitted: user.reports.count }
        end

        def suspension_json(s)
          {
            id: s.id,
            user_reason: s.user_reason,       # shown to the user in the email
            internal_note: s.internal_note,   # operators only
            starts_at: s.starts_at.iso8601,
            ends_at: s.ends_at&.iso8601,
            suspended_by: s.suspended_by.name,
            lifted_at: s.lifted_at&.iso8601,
            lifted_by: s.lifted_by&.name,
            lift_reason: s.lift_reason,
            in_effect: s.in_effect?
          }
        end
    end
  end
end
