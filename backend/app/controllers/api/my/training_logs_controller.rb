# The logged-in user's own training logs (トレーニングメモ).
#
# GET    /api/my/training_logs       一覧（新しい日付順）。絞り込み: program=<access_id>, exercise=<種目名>, from, to, page
# POST   /api/my/training_logs       記録する（閲覧権限が有効なプログラムだけ）
# GET    /api/my/training_logs/:id   詳細（編集画面用。プログラムの種目一覧つき）
# PATCH  /api/my/training_logs/:id   編集（日付・メモ・種目とセットをまとめて置き換え）
# DELETE /api/my/training_logs/:id   削除
# GET    /api/my/training_logs/export  CSV ダウンロード（W1）
#
# Authorization: every query is scoped to current_user.training_logs, so another user's log is never
# found (404). Recording/editing additionally requires a recordable access owned by the user (checked
# here and again in the model).
module Api
  module My
    class TrainingLogsController < ApplicationController
      include TrainingProgramJson

      NOT_RECORDABLE_MESSAGE = "このプログラムには記録できません。閲覧権限が有効な購入済みプログラムだけ記録できます。"

      before_action :set_log, only: %i[show update destroy]

      def index
        logs = filtered_logs
        total = logs.count
        page = [ params[:page].to_i, 1 ].max
        records = logs.includes(:exercises, :demo_program_access)
                      .order(trained_on: :desc, id: :desc)
                      .offset((page - 1) * TrainingLog::PER_PAGE).limit(TrainingLog::PER_PAGE)

        render json: {
          logs: records.map { |log| log_json(log) },
          total: total,
          page: page,
          per_page: TrainingLog::PER_PAGE,
          total_pages: (total.to_f / TrainingLog::PER_PAGE).ceil,
          filter_options: filter_options
        }
      end

      # The program content (snapshot days) is included only while the access is viewable: during a refund
      # review / after a refund, the purchased content must not be returned by any API (spec: 審査中は閲覧不可).
      def show
        render json: { log: log_json(@log, with_days: @log.demo_program_access.recordable?) }
      end

      def create
        attrs = log_params
        access = current_user.demo_program_accesses.usable.find_by(id: attrs[:program_access_id])
        return render json: { error: NOT_RECORDABLE_MESSAGE }, status: :forbidden unless access

        log = current_user.training_logs.build(demo_program_access: access)
        attrs[:exercises] ||= []
        save_log(log, attrs, :created)
      end

      def update
        unless @log.demo_program_access.recordable?
          return render json: { error: "このプログラムの閲覧権限が有効ではないため、記録を編集できません。" }, status: :forbidden
        end

        save_log(@log, log_params.except(:program_access_id), :ok)
      end

      def destroy
        @log.destroy!
        head :no_content
      end

      # GET /api/my/training_logs/export  トレーニングメモの CSV（W1。退会前にもダウンロードできる）
      # Only the user's own logs (current_user.training_logs), oldest first. One row per exercise of each log.
      def export
        logs = current_user.training_logs.includes(:exercises, :demo_program_access).order(trained_on: :asc, id: :asc)
        filename = "training-logs-#{Time.current.strftime('%Y%m%d')}.csv"
        send_data TrainingLogCsv.generate(logs), type: "text/csv; charset=utf-8", filename: filename,
                                                 disposition: "attachment"
      end

      private
        def set_log
          @log = current_user.training_logs.includes(:exercises, :demo_program_access).find_by(id: params[:id])
          render json: { error: "記録が見つかりません。" }, status: :not_found unless @log
        end

        def log_params
          params.expect(training_log: [
            :program_access_id, :trained_on, :note, :meal_note,
            exercises: [ [ :key, :duration_minutes, :distance_km, sets: [ [ :weight, :reps ] ] ] ]
          ])
        end

        def save_log(log, attrs, success_status)
          log.trained_on = attrs[:trained_on] if attrs.key?(:trained_on)
          log.note = attrs[:note] if attrs.key?(:note)
          log.meal_note = attrs[:meal_note] if attrs.key?(:meal_note)
          log.replace_exercises(attrs[:exercises]) if attrs.key?(:exercises)

          if log.save
            render json: { log: log_json(log.reload) }, status: success_status
          else
            render json: { errors: log_errors(log) }, status: :unprocessable_content
          end
        end

        # Errors keyed by field: "trained_on", "note", "exercises", "base", "exercises.0" (per exercise).
        def log_errors(log)
          errors = Hash.new { |h, k| h[k] = [] }
          log.errors.each do |error|
            next if error.attribute.to_s.start_with?("exercises.")

            errors[error.attribute.to_s] << error.full_message
          end
          log.active_exercises.each_with_index do |ex, i|
            ex.errors.each { |error| errors["exercises.#{i}"] << error.message }
          end
          errors.transform_values(&:uniq)
        end

        def filtered_logs
          logs = current_user.training_logs
          logs = logs.where(demo_program_access_id: params[:program]) if params[:program].present?
          if params[:exercise].present?
            logs = logs.where(id: TrainingLogExercise.where(exercise_name: params[:exercise].to_s).select(:training_log_id))
          end
          if (from = parse_date(params[:from]))
            logs = logs.where(trained_on: from..)
          end
          if (to = parse_date(params[:to]))
            logs = logs.where(trained_on: ..to)
          end
          logs
        end

        def parse_date(value)
          Date.iso8601(value.to_s) if value.present?
        rescue Date::Error
          nil
        end

        # Choices for the filters: programs and exercise names that appear in the user's own logs.
        def filter_options
          own_logs = current_user.training_logs
          {
            programs: current_user.demo_program_accesses.where(id: own_logs.select(:demo_program_access_id))
                                  .order(granted_at: :desc).map { |a| training_program_json(a, with_days: false) },
            exercises: TrainingLogExercise.where(training_log_id: own_logs.select(:id))
                                          .distinct.order(:exercise_name).pluck(:exercise_name)
          }
        end

        def log_json(log, with_days: false)
          {
            id: log.id,
            trained_on: log.trained_on.iso8601,
            note: log.note,
            meal_note: log.meal_note,
            program: training_program_json(log.demo_program_access, with_days: with_days),
            exercises: log.exercises.map do |ex|
              { key: ex.exercise_key, name: ex.exercise_name, sets: ex.sets.map { |s| s.slice("weight", "reps") },
                duration_minutes: ex.duration_minutes, distance_km: ex.distance_km&.to_f }
            end,
            created_at: log.created_at.iso8601,
            updated_at: log.updated_at.iso8601
          }
        end
    end
  end
end
