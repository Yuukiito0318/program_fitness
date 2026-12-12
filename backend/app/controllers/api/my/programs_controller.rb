# The logged-in user's own programs (drafts).
#
# GET    /api/my/programs      自分のプログラム一覧
# POST   /api/my/programs      下書きを新規作成
# GET    /api/my/programs/:id  詳細・プレビュー
# PATCH  /api/my/programs/:id  下書きを編集（トレーニング日・種目はまとめて置き換え）
# DELETE /api/my/programs/:id  下書きを削除
#
# Authorization: every query is scoped to current_user.programs, so another user's
# program is never found (404) — ownership is enforced on the server, not only in the UI.
module Api
  module My
    class ProgramsController < ApplicationController
      before_action :set_program, only: %i[show update destroy]
      before_action :require_editable, only: %i[update destroy]

      def index
        programs = current_user.programs.includes(days: :exercises).order(updated_at: :desc)
        render json: { programs: programs.map { |p| program_summary_json(p) } }
      end

      def show
        render json: { program: program_detail_json(@program) }
      end

      def create
        save_program(current_user.programs.build, :created)
      end

      def update
        save_program(@program, :ok)
      end

      def destroy
        @program.destroy!
        head :no_content
      end

      private
        def set_program
          @program = current_user.programs.includes(days: :exercises).find_by(id: params[:id])
          render json: { error: "プログラムが見つかりません。" }, status: :not_found unless @program
        end

        # Only drafts without buyers can be edited or deleted (spec: 購入者が1人でもいれば内容を変更できない;
        # S4: with 0 buyers a program on sale / suspended can be returned to draft and then edited).
        def require_editable
          return if @program.content_editable?

          message = if @program.admin_locked?
            @program.admin_locked_message
          elsif @program.has_buyers?
            "購入者がいるプログラムは、内容を変更・削除できません。"
          else
            "下書き以外のプログラムは編集・削除できません。購入者がいない場合は、下書きに戻してから編集してください。"
          end
          render json: { error: message }, status: :conflict
        end

        def program_params
          params.expect(program: [
            :title, :description, :target_audience, :equipment, :genre, :category,
            :duration_value, :duration_unit, :split_method, :price,
            days: [ [ :name, :note, :meal_note,
                      exercises: [ [ :name, :sets, :reps, :weight, :rest, :note, :duration_minutes, :distance_km ] ] ] ]
          ])
        end

        # Saves the program with its days and exercises in one transaction.
        # When "days" is sent, the existing days/exercises are replaced by the sent list (in order).
        def save_program(program, success_status)
          attrs = program_params
          days = attrs.delete(:days)

          if days && days.size > Program::MAX_DAYS
            return render json: { errors: { "base" => [ "トレーニング日は#{Program::MAX_DAYS}日までです" ] } },
                          status: :unprocessable_content
          end

          saved = false
          Program.transaction do
            program.assign_attributes(attrs)
            replace_days(program, days) unless days.nil?
            saved = program.save
            raise ActiveRecord::Rollback unless saved
          end

          if saved
            render json: { program: program_detail_json(program.reload) }, status: success_status
          else
            render json: { errors: program_errors(program) }, status: :unprocessable_content
          end
        end

        # Rows where nothing was entered are skipped, so a draft can be saved with only a title
        # (the new-program form starts with one empty day and exercise). Partly filled rows are kept and validated.
        # The index each row had in the request is remembered so errors point at the right form field.
        def replace_days(program, days)
          program.days.each(&:mark_for_destruction)
          @request_index = {}.compare_by_identity
          position = 0
          days.each_with_index do |day_params, i|
            exercises = Array(day_params[:exercises]).first(ProgramDay::MAX_EXERCISES + 1)
                                                     .each_with_index.reject { |ex, _| blank_exercise?(ex) }
            next if exercises.empty? && blank_values?(day_params[:name], day_params[:note], day_params[:meal_note])

            position += 1
            day = program.days.build(position: position, name: day_params[:name].to_s, note: day_params[:note],
                                     meal_note: day_params[:meal_note])
            @request_index[day] = i
            exercises.each_with_index do |(ex, j), k|
              exercise = day.exercises.build(
                position: k + 1, name: ex[:name].to_s, sets: ex[:sets], reps: ex[:reps],
                weight: ex[:weight], rest: ex[:rest], note: ex[:note],
                duration_minutes: ex[:duration_minutes], distance_km: ex[:distance_km]
              )
              @request_index[exercise] = j
            end
          end
        end

        def blank_exercise?(ex)
          blank_values?(*ex.values_at(:name, :sets, :reps, :weight, :rest, :note, :duration_minutes, :distance_km))
        end

        def blank_values?(*values)
          values.all? { |v| v.to_s.strip.empty? }
        end

        def request_index(record, fallback)
          @request_index&.fetch(record, nil) || fallback
        end

        # Errors keyed by field path, e.g. "title", "days.0.name", "days.1.exercises.2.sets".
        def program_errors(program)
          errors = Hash.new { |h, k| h[k] = [] }
          program.errors.each do |error|
            next if error.attribute.to_s.start_with?("days")

            errors[error.attribute.to_s] << error.full_message
          end
          program.active_days.each_with_index do |day, day_index|
            i = request_index(day, day_index)
            day.errors.each do |error|
              next if error.attribute.to_s.start_with?("exercises")

              errors["days.#{i}.#{error.attribute}"] << error.full_message
            end
            day.active_exercises.each_with_index do |exercise, exercise_index|
              j = request_index(exercise, exercise_index)
              exercise.errors.each do |error|
                errors["days.#{i}.exercises.#{j}.#{error.attribute}"] << error.full_message
              end
            end
          end
          errors
        end

        def program_summary_json(program)
          days = program.days
          {
            id: program.id,
            status: program.status,
            title: program.title,
            genre: program.genre,
            genre_label: program.genre_label,
            category: program.category,
            duration_value: program.duration_value,
            duration_unit: program.duration_unit,
            split_method: program.split_method,
            price: program.price,
            days_count: days.size,
            exercises_count: days.sum { |d| d.exercises.size },
            published_at: program.published_at&.iso8601,
            updated_at: program.updated_at.iso8601
          }.merge(sale_state_json(program))
        end

        # Which sale operations are possible now (the API refuses the others as well).
        # While suspended by an operator (M6) nothing is possible; the reason and time are shown to the seller (M7).
        def sale_state_json(program)
          buyers = program.buyers_count
          suspension = program.current_admin_suspension
          blocked_reason = if program.admin_locked?
            program.admin_locked_message
          elsif !program.draft? && buyers.positive?
            "購入者がいるため、下書きに戻せません。"
          end
          {
            status_label: program.status_label,
            buyers_count: buyers,
            can_edit: program.draft? && buyers.zero?,
            can_start_sale: program.draft?,
            can_suspend: program.published?,
            can_resume: program.suspended?,
            can_return_to_draft: (program.published? || program.suspended?) && buyers.zero?,
            return_to_draft_blocked_reason: blocked_reason,
            # 4-4: which of the operator's three restrictions, and what it means for buyers
            admin_suspension: suspension && {
              reason: suspension.reason, suspended_at: suspension.created_at.iso8601, kind: program.admin_restriction_kind,
              label: program.admin_restriction[:label], buyers_can_view: program.admin_restriction[:buyers_can_view],
              releasable: program.admin_restriction[:releasable]
            }
          }
        end

        def program_detail_json(program)
          program_summary_json(program).merge(
            description: program.description,
            target_audience: program.target_audience,
            equipment: program.equipment,
            wellness_notice: program.wellness? ? Program::WELLNESS_NOTICE : nil,
            days: program.days.map do |day|
              {
                name: day.name,
                note: day.note,
                meal_note: day.meal_note,
                exercises: day.exercises.map do |ex|
                  ex.slice(:name, :sets, :reps, :weight, :rest, :note, :duration_minutes)
                    .merge("distance_km" => ex.distance_km&.to_f)
                end
              }
            end,
            missing_items: program.missing_items,
            creator: creator_json(program.user),
            created_at: program.created_at.iso8601
          )
        end

        # Creator profile shown with the program (spec: 販売者情報). No email, birth date, or age value:
        # only whether the confirmed seller requirements are met.
        def creator_json(user)
          {
            nickname: user.nickname,
            bio: user.bio,
            training_years: user.training_years,
            seller_requirements: user.seller_requirements
          }
        end
    end
  end
end
