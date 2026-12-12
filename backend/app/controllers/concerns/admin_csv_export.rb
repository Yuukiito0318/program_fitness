# 4-1 CSV出力 for the operator lists. Each list controller has
#   before_action :require_csv_export_access!, only: :export
#   def export = send_admin_csv(list: "users", scope: filtered_..., columns: CSV_COLUMNS)
# where the scope is the SAME filtered query as the list screen (the current search conditions), in the same order.
#
# - Only operators with csv_export_access (checked here on the server; the button is hidden for the others).
# - Columns marked personal: true (email addresses, birth dates, names written by guests) are included only when the
#   operator also has personal_info_access. The list screens say which is the case next to the button.
# - Text: CsvText (UTF-8 with a BOM, formula neutralizing), the same as the training log CSV.
# - Every export is written to the audit log (export_csv): which list, the conditions, the number of rows and whether
#   the personal columns were included.
# - At most MAX_ROWS rows (assumption, not decided): above that nothing is exported and the operator is asked to narrow
#   the conditions (422), so a file is never silently cut short.
module AdminCsvExport
  extend ActiveSupport::Concern

  MAX_ROWS = 10_000
  LISTS = {
    "users" => "ユーザー", "programs" => "商品", "orders" => "購入・販売履歴", "refund_requests" => "返金審査",
    "reviews" => "レビュー", "reports" => "通報", "inquiries" => "問い合わせ", "sales" => "決済・売上・支払い"
  }.freeze
  # Parameters that are not search conditions
  IGNORED_PARAMS = %w[controller action format page].freeze

  private
    def require_csv_export_access!
      return if current_admin.csv_export_access?

      render json: { error: "CSVで出力する権限がありません。" }, status: :forbidden
    end

    # columns: [{ header:, value: ->(record) { ... }, personal: true|false }, ...]
    def send_admin_csv(list:, scope:, columns:)
      count = scope.count
      if count > MAX_ROWS
        return render json: { error: "該当が#{count.to_fs(:delimited)}件あり、CSVで出力できる上限（#{MAX_ROWS.to_fs(:delimited)}件）を超えています。条件を絞ってから出力してください。" },
                      status: :unprocessable_content
      end

      personal = current_admin.personal_info_access?
      used = columns.reject { |c| c[:personal] && !personal }
      rows = [ used.map { |c| c[:header] } ]
      scope.each { |record| rows << used.map { |c| c[:value].call(record) } }

      audit!("export_csv", nil, { list: list, list_label: LISTS.fetch(list), conditions: csv_conditions, count: count,
                                  personal_info: personal })
      send_data CsvText.generate(rows), type: "text/csv; charset=utf-8",
                                        filename: "#{list}-#{Time.current.strftime('%Y%m%d-%H%M%S')}.csv"
    end

    # The search conditions as given (for the audit log)
    def csv_conditions
      request.query_parameters.except(*IGNORED_PARAMS).transform_values { |v| v.to_s.first(100) }.compact_blank
    end

    # Shared cell formats
    def csv_time(time) = time&.in_time_zone&.strftime("%Y-%m-%d %H:%M")
    def csv_user_name(user) = user && admin_display_name(user)
    def csv_user_email(user) = user && !user.personal_data_erased? ? user.email_address : nil
    def csv_yes(value) = value ? "はい" : "いいえ"
end
