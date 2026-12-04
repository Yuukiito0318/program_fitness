# W8: erase the personal data and delete the training logs of users whose retention period after withdrawal has
# passed (the same processing as the recurring WithdrawnUserPurgeJob). Safe to run any number of times.
#
#   ruby bin/rails withdrawn_users:purge
#   ruby bin/rails withdrawn_users:list     # withdrawn users and when their data is (or was) erased
namespace :withdrawn_users do
  desc "Erase personal data and training logs of withdrawn users past the retention period (W8)"
  task purge: :environment do
    count = WithdrawnUserPurge.run(logger: nil)
    period = ActiveSupport::Duration.build(User.withdrawn_retention_period.to_i).inspect
    puts "保存期間（#{period}）を過ぎた退会者 #{count} 人の個人情報を消し、トレーニングメモを削除しました。"
  end

  # Development only: move a withdrawal date into the past to try the purge without waiting a year.
  #   ruby bin/rails withdrawn_users:backdate EMAIL=<メールアドレス> DAYS=366   （または ID=<ユーザーID>）
  desc "Development only: move a withdrawn user's withdrawal date DAYS days into the past"
  task backdate: :environment do
    abort "withdrawn_users:backdate は開発環境（RAILS_ENV=development）でのみ実行できます。" unless Rails.env.development?

    user = if ENV["ID"].present?
      User.find_by(id: ENV["ID"])
    else
      User.find_by(email_address: ENV["EMAIL"].to_s.strip.downcase)
    end
    abort "ユーザーが見つかりません（EMAIL=<メールアドレス> または ID=<ユーザーID> を指定してください）。" unless user
    abort "このユーザーは退会していません: ##{user.id}" unless user.withdrawn?
    days = Integer(ENV.fetch("DAYS", "366"), exception: false)
    abort "DAYS は日数（整数）で指定してください。" unless days&.positive?

    user.update_columns(withdrawn_at: days.days.ago)
    puts "##{user.id} の退会日時を #{user.withdrawn_at.strftime('%Y-%m-%d %H:%M')} に変更しました" \
         "（個人情報の削除予定：#{user.personal_data_erasable_at.strftime('%Y-%m-%d %H:%M')}）。"
  end

  desc "List withdrawn users (id, withdrawn at, erase date)"
  task list: :environment do
    users = User.withdrawn.order(:withdrawn_at)
    puts "退会者はいません。" if users.none?
    users.each do |u|
      state = u.personal_data_erased? ? "個人情報削除済み（#{u.personal_data_erased_at.strftime('%Y-%m-%d %H:%M')}）" :
                                        "保存期間中（#{u.personal_data_erasable_at.strftime('%Y-%m-%d %H:%M')} 以降に削除）"
      puts "##{u.id} 退会 #{u.withdrawn_at.strftime('%Y-%m-%d %H:%M')}（#{User::WITHDRAWAL_KINDS[u.withdrawal_kind]}）#{state}"
    end
  end
end
