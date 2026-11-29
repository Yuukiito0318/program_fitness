# GET /api/admin/operators  担当者の選択肢（有効な運営者の ID と名前のみ）
# Used only by the inquiry screen, so it needs the inquiry management permission.
module Api
  module Admin
    class OperatorsController < BaseController
      before_action :require_inquiry_management_access!

      def index
        render json: { operators: AdminUser.enabled.order(:id).map { |a| { id: a.id, name: a.name } } }
      end
    end
  end
end
