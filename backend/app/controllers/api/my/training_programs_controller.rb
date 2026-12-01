# Programs the logged-in user can record training for.
#
# GET /api/my/training_programs
#
# Purchases are demo orders (development / test only: the checkout demo or rails dev:grant_program_access).
# Only active ones that are viewable (not under refund review / refunded) are listed. Real purchases are not
# implemented, so in any other environment the list is always empty.
module Api
  module My
    class TrainingProgramsController < ApplicationController
      include TrainingProgramJson

      def index
        accesses = current_user.demo_program_accesses.usable.order(granted_at: :desc)
        render json: {
          programs: accesses.map { |a| training_program_json(a) },
          dev_demo_access_enabled: DemoProgramAccess.enabled_environment?
        }
      end
    end
  end
end
