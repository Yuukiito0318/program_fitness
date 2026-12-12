# 4-1: CSV出力の権限（新設）
class AddCsvExportAccessToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :csv_export_access, :boolean, null: false, default: false
  end
end
