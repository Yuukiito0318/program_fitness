# GET /api/avatars/:public_id  プロフィール画像（1-2）。ログイン不要。
#
# Addressed by the user's random public_id (never the user id or email). Not served for withdrawn users (404).
# Sent through the API (same origin as the screens), with the stored type and a fixed file name.
module Api
  class AvatarsController < ApplicationController
    allow_unauthenticated_access

    def show
      user = User.not_withdrawn.find_by(public_id: params[:public_id].to_s)
      return head :not_found unless user&.avatar&.attached?

      blob = user.avatar.blob
      response.headers["Cache-Control"] = "private, max-age=300"
      send_data blob.download, type: blob.content_type, disposition: "inline", filename: blob.filename.to_s
    end
  end
end
