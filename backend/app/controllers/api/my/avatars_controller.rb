# POST   /api/my/avatar  プロフィール画像の登録・変更（1-2。multipart の avatar）
# DELETE /api/my/avatar  削除
#
# JPEG / PNG / WebP up to 2MB, checked here from the file contents (not the name or the browser's claim). Stored as is
# (no resizing). The stored file name is fixed ("avatar.jpg" etc.), so it never carries the original name.
module Api
  module My
    class AvatarsController < ApplicationController
      include UserJson

      rate_limit to: 20, within: 10.minutes, only: :create, with: -> { render_rate_limited }

      EXTENSIONS = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp" }.freeze

      def create
        file = params[:avatar]
        unless file.respond_to?(:read) && file.respond_to?(:size)
          return render json: { errors: { "avatar" => [ "画像ファイルを選んでください" ] } }, status: :unprocessable_content
        end
        if file.size > User::AVATAR_MAX_BYTES
          return render json: { errors: { "avatar" => [ "画像は2MBまでです" ] } }, status: :unprocessable_content
        end

        type = Marcel::MimeType.for(file.tempfile)
        unless User::AVATAR_CONTENT_TYPES.include?(type)
          return render json: { errors: { "avatar" => [ "JPEG・PNG・WebP の画像を選んでください" ] } }, status: :unprocessable_content
        end

        file.tempfile.rewind
        current_user.avatar.attach(io: file.tempfile, filename: "avatar.#{EXTENSIONS[type]}", content_type: type,
                                   identify: false)
        UserChangeEvent.record!(current_user, [ "avatar" ]) # 4-3: the item name and time only
        render json: { message: "プロフィール画像を登録しました。", user: user_json(current_user.reload) }
      end

      def destroy
        if current_user.avatar.attached?
          current_user.avatar.purge
          UserChangeEvent.record!(current_user, [ "avatar" ])
        end
        render json: { message: "プロフィール画像を削除しました。", user: user_json(current_user.reload) }
      end
    end
  end
end
