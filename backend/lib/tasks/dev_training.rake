# Development-only: give a user access to record training logs for a program, in place of a purchase.
#
# Creates demo orders directly (the checkout demo also creates them). Real purchases / payments / refunds are NOT
# implemented: this is not purchase data, has no payment state, and does nothing outside development
# (DemoProgramAccess also refuses to create or use rows there). Use it for states the screens cannot make,
# e.g. an order purchased long ago (HOURS_AGO).
#
#   ruby bin/rails dev:grant_program_access EMAIL=user@example.com PROGRAM=4 [METHOD=card|konbini] [HOURS_AGO=80]
#   ruby bin/rails dev:revoke_program_access EMAIL=user@example.com PROGRAM=4
#   ruby bin/rails dev:list_program_accesses [EMAIL=user@example.com]
#   ruby bin/rails dev:backdate_refund_request ID=1 DAYS=6   # 返金申請の日時を過去にずらす（販売者の期限切れの確認用）
#
# METHOD is only a display label of the demo order (no payment). HOURS_AGO sets the purchase completion time
# in the past, e.g. HOURS_AGO=80 to check that the 72-hour refund window has closed.
namespace :dev do
  def training_dev_only!
    abort "このタスクは開発環境専用です。" unless Rails.env.development?
  end

  def training_find_user!
    User.find_by(email_address: ENV["EMAIL"].to_s.strip.downcase) or abort "EMAIL=<ユーザーのメールアドレス> を指定してください。"
  end

  desc "Grant a development-only demo access (stand-in for a purchase) to record training logs"
  task grant_program_access: :environment do
    training_dev_only!
    user = training_find_user!
    program = Program.includes(days: :exercises).find_by(id: ENV["PROGRAM"]) or abort "PROGRAM=<プログラムID> を指定してください。"
    abort "公開中のプログラムだけ付与できます（dev:publish_program で公開してください）。" unless program.published?
    if user.demo_program_accesses.active.exists?(program: program)
      abort "すでに有効なデモアクセスがあります: #{user.email_address} / ##{program.id}"
    end

    method = ENV.fetch("METHOD", "card")
    abort "METHOD は card または konbini で指定してください。" unless DemoProgramAccess::PAYMENT_METHODS.key?(method)
    hours_ago = ENV.fetch("HOURS_AGO", "0")
    abort "HOURS_AGO は 0 以上の整数で指定してください。" unless hours_ago.match?(/\A\d+\z/)

    access = DemoProgramAccess.grant!(user: user, program: program, payment_method: method,
                                      purchased_at: hours_ago.to_i.hours.ago)
    puts "開発用デモアクセスを付与しました（購入データではありません）: access ##{access.id} #{access.order_number} " \
         "#{user.email_address} → ##{program.id} #{program.title} 購入完了: #{access.purchased_at.strftime('%Y-%m-%d %H:%M')} " \
         "返金申請期限: #{access.refund_deadline_at.strftime('%Y-%m-%d %H:%M')}"
  end

  desc "Move a refund request's request time into the past (development only; e.g. to pass the seller deadline)"
  task backdate_refund_request: :environment do
    training_dev_only!
    request = RefundRequest.find_by(id: ENV["ID"]) or abort "ID=<返金申請ID> を指定してください。"
    days = ENV.fetch("DAYS", "")
    abort "DAYS=<日数> を指定してください。" unless days.match?(/\A\d+\z/)

    shift = days.to_i.days
    request.update_columns(requested_at: request.requested_at - shift, seller_deadline_at: request.seller_deadline_at - shift)
    puts "返金申請 ##{request.id} の日時を#{days}日前にずらしました。販売者の対応期限: #{request.seller_deadline_at.strftime('%Y-%m-%d %H:%M')}"
  end

  desc "Revoke a development-only demo access (existing training logs are kept)"
  task revoke_program_access: :environment do
    training_dev_only!
    user = training_find_user!
    access = user.demo_program_accesses.active.find_by(program_id: ENV["PROGRAM"]) or abort "有効なデモアクセスが見つかりません。"
    access.revoke!
    puts "取り消しました: access ##{access.id}（記録は残ります。新しい記録・編集はできなくなります）"
  end

  desc "List development-only demo accesses"
  task list_program_accesses: :environment do
    training_dev_only!
    scope = DemoProgramAccess.includes(:user).order(:id)
    scope = scope.where(user: training_find_user!) if ENV["EMAIL"].present?
    scope.each do |a|
      state = a.revoked_at ? "取り消し済み" : "有効"
      refund = a.refund_request ? " 返金申請##{a.refund_request.id}:#{a.refund_request.current_status_label}" : ""
      puts "##{a.id} #{a.order_number} #{a.user.email_address} program=#{a.program_id || '(削除済み)'} #{a.title} " \
           "[#{state}] 購入完了=#{a.purchased_at.strftime('%Y-%m-%d %H:%M')} logs=#{a.training_logs.count}#{refund}"
    end
  end
end
