# Operator inquiry management.
#
# GET   /api/admin/inquiries      一覧・検索（status / category / source / received_from / received_to / q / page）
# GET   /api/admin/inquiries/:id  詳細（やりとり・内部メモ・履歴）。閲覧は操作履歴に記録
# PATCH /api/admin/inquiries/:id  対応状況・担当者・回答予定日の変更 { status, assigned_admin_id, expected_reply_on }
#
# Policy 5: viewing, replying and changing status all require the inquiry management permission
# (checked here on the server for every action). Contact emails / account emails are personal
# information: shown only to operators who also have the personal information permission.
module Api
  module Admin
    class InquiriesController < BaseController
      include SafeMailDelivery

      PER_PAGE = 20

      before_action :require_inquiry_management_access!
      before_action :set_inquiry, only: %i[show update]
      before_action :require_csv_export_access!, only: :export

      def index
        inquiries = filtered_inquiries
        total = inquiries.count
        page = [ params[:page].to_i, 1 ].max
        records = inquiries.offset((page - 1) * PER_PAGE).limit(PER_PAGE)
        render json: {
          inquiries: records.map { |i| summary_json(i) },
          total: total, page: page, per_page: PER_PAGE, total_pages: (total.to_f / PER_PAGE).ceil
        }
      end

      # GET /api/admin/inquiries/export  CSV出力（4-1。問い合わせ管理の権限もある運営者だけ）
      def export
        send_admin_csv(list: "inquiries", scope: filtered_inquiries, columns: [
          { header: "問い合わせNo.", value: ->(i) { i.id } },
          { header: "受付", value: ->(i) { i.member? ? "ログインして送信" : "ログインなしの窓口" } },
          { header: "カテゴリー", value: ->(i) { Inquiry::CATEGORIES[i.category] } },
          { header: "件名", value: ->(i) { i.subject } },
          { header: "対応状況", value: ->(i) { i.status_label } },
          { header: "利用者ID", value: ->(r) { r.user&.id } },
          { header: "利用者", value: ->(r) { csv_user_name(r.user) } },
          { header: "利用者のメールアドレス", value: ->(r) { csv_user_email(r.user) }, personal: true },
          { header: "名前（ログインなし）", value: ->(i) { i.contact_name }, personal: true },
          { header: "連絡先メールアドレス（ログインなし）", value: ->(i) { i.contact_email }, personal: true },
          { header: "担当者", value: ->(i) { i.assigned_admin&.name } },
          { header: "受信日時", value: ->(i) { csv_time(i.created_at) } },
          { header: "最後のやりとり", value: ->(i) { csv_time(i.last_message_at) } }
        ])
      end

      def show
        audit!("view_inquiry", @inquiry)
        render json: { inquiry: detail_json(@inquiry) }
      end

      def update
        changes = {}
        if params.key?(:status)
          return render_field_error("status", "対応状況が正しくありません") unless Inquiry.statuses.key?(params[:status])

          changes[:status] = params[:status]
        end
        if params.key?(:assigned_admin_id)
          admin_id = params[:assigned_admin_id].presence
          # Invited (password not set) and disabled operators cannot be assigned
          if admin_id && !AdminUser.enabled.activated.exists?(id: admin_id)
            return render_field_error("assigned_admin_id", "担当者が正しくありません")
          end

          changes[:assigned_admin_id] = admin_id&.to_i
        end
        if params.key?(:expected_reply_on)
          raw = params[:expected_reply_on].presence
          date = raw && parse_date(raw)
          return render_field_error("expected_reply_on", "回答予定日の形式が正しくありません") if raw && date.nil?

          changes[:expected_reply_on] = date
        end

        expected_date_changed = false
        Inquiry.transaction do
          before = @inquiry.slice(:status, :assigned_admin_id, :expected_reply_on)
          @inquiry.update!(changes)
          expected_date_changed = @inquiry.expected_reply_on.present? && before["expected_reply_on"] != @inquiry.expected_reply_on
          record_change_events(before, expected_date_changed)
        end

        # Policy 7: notify the new expected reply date. The date is already saved; a mail failure never undoes it.
        mail_queued = nil
        if expected_date_changed
          mail_queued = deliver_mail_safely("expected reply date ##{@inquiry.id}") { InquiryMailer.expected_reply_date(@inquiry) }
          Notifier.inquiry_expected_reply_date(@inquiry) # 通知（N1）: logged-in inquiries only
        end

        message = "更新しました。"
        message += mail_queued ? "回答予定日を利用者にメールで通知します。" : "（回答予定日のメール通知は送信できませんでした）" unless mail_queued.nil?
        render json: { message: message, inquiry: detail_json(@inquiry.reload) }
      end

      private
        def filtered_inquiries
          inquiries = Inquiry.includes(:user, :matched_user, :assigned_admin).order(created_at: :desc, id: :desc)
          inquiries = inquiries.where(status: params[:status]) if Inquiry.statuses.key?(params[:status])
          inquiries = inquiries.where(category: params[:category]) if Inquiry::CATEGORIES.key?(params[:category])
          inquiries = inquiries.where(source: params[:source]) if Inquiry.sources.key?(params[:source])
          if (from = parse_date(params[:received_from]))
            inquiries = inquiries.where(created_at: from.beginning_of_day..)
          end
          if (to = parse_date(params[:received_to]))
            inquiries = inquiries.where(created_at: ..to.end_of_day)
          end
          if (q = params[:q].to_s.strip.first(100)).present?
            pattern = "%#{Inquiry.sanitize_sql_like(q)}%"
            conditions = [ "inquiries.subject ILIKE :p", "users.nickname ILIKE :p", "inquiries.contact_name ILIKE :p" ]
            if current_admin.personal_info_access?
              conditions += [ "users.email_address ILIKE :p", "inquiries.contact_email ILIKE :p" ]
            end
            inquiries = inquiries.left_joins(:user).where(conditions.join(" OR "), p: pattern)
          end
          inquiries
        end

        def set_inquiry
          @inquiry = Inquiry.includes(:user, :matched_user, :assigned_admin, messages: :admin_user, notes: :admin_user)
                            .find_by(id: params[:id])
          render json: { error: "お問い合わせが見つかりません。" }, status: :not_found unless @inquiry
        end

        def record_change_events(before, expected_date_changed)
          if before["status"] != @inquiry.status
            @inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "status_changed",
                                    data: { from: before["status"], to: @inquiry.status })
          end
          if before["assigned_admin_id"] != @inquiry.assigned_admin_id
            @inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "assigned",
                                    data: { to: @inquiry.assigned_admin&.name })
          end
          if expected_date_changed
            @inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "expected_reply_set",
                                    data: { date: @inquiry.expected_reply_on.iso8601 })
          end
          audit!("update_inquiry", @inquiry, { status: @inquiry.status, assigned_admin_id: @inquiry.assigned_admin_id,
                                               expected_reply_on: @inquiry.expected_reply_on&.iso8601 })
        end

        def render_field_error(field, message)
          render json: { errors: { field => [ message ] } }, status: :unprocessable_content
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        def user_json(user)
          return nil unless user

          admin_user_ref(user, with_suspended: true) # F5: withdrawn / erased users are shown as such (BaseController)
        end

        def summary_json(i)
          json = {
            id: i.id,
            source: i.source,
            category: i.category,
            subject: i.subject,
            status: i.status,
            user: user_json(i.user),
            contact_name: i.contact_name,
            # Registered account with the same email as a guest inquiry (operators only).
            matched_user: user_json(i.matched_user),
            assigned_admin: i.assigned_admin && { id: i.assigned_admin.id, name: i.assigned_admin.name },
            created_at: i.created_at.iso8601,
            last_message_at: i.last_message_at.iso8601
          }
          json[:contact_email] = i.contact_email if current_admin.personal_info_access?
          json
        end

        def detail_json(i)
          admin_names = AdminUser.where(id: i.events.where(actor_type: "admin").select(:actor_id)).pluck(:id, :name).to_h
          summary_json(i).merge(
            expected_reply_on: i.expected_reply_on&.iso8601,
            messages: i.messages.map do |m|
              { id: m.id, from: m.sender_type, admin_name: m.admin_user&.name, body: m.body, created_at: m.created_at.iso8601 }
            end,
            notes: i.notes.map { |n| { id: n.id, admin_name: n.admin_user.name, body: n.body, created_at: n.created_at.iso8601 } },
            events: i.events.map do |e|
              actor = case e.actor_type
              when "user" then "利用者"
              when "guest" then "利用者（ログインなし）"
              else admin_names[e.actor_id] || "運営者##{e.actor_id}"
              end
              { id: e.id, action: e.action, action_label: InquiryEvent::ACTIONS[e.action], actor: actor,
                data: e.data, created_at: e.created_at.iso8601 }
            end,
            personal_info_visible: current_admin.personal_info_access?
          )
        end
    end
  end
end
