# お知らせ配信（運営, N5-N7）. Every enabled operator may create / edit / publish (N6: no new permission).
#
# GET   /api/admin/announcements       一覧（下書き・配信済み、配信日時、最終更新日時）20件ずつ
# GET   /api/admin/announcements/:id   詳細
# POST  /api/admin/announcements       作成（下書き） { title, body }
# PATCH /api/admin/announcements/:id   編集 { title, body }（配信後も編集できる。利用者には最新の内容を表示）
# POST  /api/admin/announcements/:id/publication  配信（AnnouncementPublicationsController）
# DELETE /api/admin/announcements/:id/publication 配信取り消し { reason }（P7。取り消し済みは編集・再配信できない）
#
# Create / edit / publish are recorded in the operator audit log.
module Api
  module Admin
    class AnnouncementsController < BaseController
      before_action :set_announcement, only: %i[show update]

      def index
        scope = Announcement.includes(:created_by, :updated_by).order(Arel.sql("published_at DESC NULLS FIRST"), id: :desc)
        scope = scope.where(status: params[:status]) if Announcement.statuses.key?(params[:status])
        total = scope.count
        page = [ params[:page].to_i, 1 ].max
        records = scope.offset((page - 1) * Announcement::PER_PAGE).limit(Announcement::PER_PAGE)
        render json: { announcements: records.map { |a| announcement_json(a) }, total: total, page: page,
                       per_page: Announcement::PER_PAGE, total_pages: (total.to_f / Announcement::PER_PAGE).ceil }
      end

      def show
        render json: { announcement: announcement_json(@announcement, detail: true) }
      end

      def create
        announcement = Announcement.new(announcement_params.merge(created_by: current_admin, updated_by: current_admin))
        if announcement.save
          audit!("create_announcement", announcement, { title: announcement.title })
          render json: { message: "下書きを保存しました。", announcement: announcement_json(announcement, detail: true) },
                 status: :created
        else
          render_validation_errors(announcement)
        end
      end

      def update
        if @announcement.retracted?
          return render json: { error: "配信を取り消したお知らせは編集できません。新しく作成してください。" }, status: :conflict
        end

        @announcement.assign_attributes(announcement_params.merge(updated_by: current_admin))
        changed = @announcement.changed - %w[updated_by_id]
        if @announcement.save
          audit!("update_announcement", @announcement, { status: @announcement.status, changed: changed })
          message = @announcement.published? ? "保存しました。利用者には最新の内容が表示されます。" : "下書きを保存しました。"
          render json: { message: message, announcement: announcement_json(@announcement, detail: true) }
        else
          render_validation_errors(@announcement)
        end
      end

      private
        def set_announcement
          @announcement = Announcement.find_by(id: params[:id])
          render json: { error: "お知らせが見つかりません。" }, status: :not_found unless @announcement
        end

        def announcement_params
          params.permit(:title, :body).to_h.symbolize_keys.slice(:title, :body)
        end

        def announcement_json(a, detail: false)
          json = {
            id: a.id,
            title: a.title,
            status: a.status,
            status_label: a.status_label,
            published_at: a.published_at&.iso8601,
            content_updated_at: a.content_updated_at&.iso8601,
            updated_at: a.updated_at.iso8601,
            created_by: a.created_by.name,
            updated_by: a.updated_by.name,
            retracted_at: a.retracted_at&.iso8601,
            retracted_by: a.retracted_by&.name,
            retraction_reason: a.retraction_reason
          }
          json[:body] = a.body if detail
          json
        end
    end
  end
end
