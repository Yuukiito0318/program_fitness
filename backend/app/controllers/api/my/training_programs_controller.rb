# Programs the logged-in user can record training for.
#
# GET /api/my/training_programs
#
# Purchases are not implemented: in development/test these are the user's active development-only demo
# accesses (rails dev:grant_program_access). In any other environment the list is always empty.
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
