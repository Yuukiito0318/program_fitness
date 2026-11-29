# POST /api/admin/inquiries/:inquiry_id/notes  運営内部メモを追加 { body }
# Notes are operator-only: never returned by user APIs and never included in emails.
module Api
  module Admin
    class InquiryNotesController < BaseController
      before_action :require_inquiry_management_access!

      def create
        inquiry = Inquiry.find_by(id: params[:inquiry_id])
        return render json: { error: "お問い合わせが見つかりません。" }, status: :not_found unless inquiry

        note = inquiry.notes.build(admin_user: current_admin, body: params[:body].to_s)
        unless note.valid?
          return render json: { errors: { "body" => note.errors.full_messages_for(:body) } }, status: :unprocessable_content
        end

        Inquiry.transaction do
          note.save!
          inquiry.events.create!(actor_type: "admin", actor_id: current_admin.id, action: "note_added", data: { note_id: note.id })
          audit!("add_inquiry_note", inquiry, { note_id: note.id })
        end
        render json: { message: "内部メモを追加しました。" }, status: :created
      end
    end
  end
end
