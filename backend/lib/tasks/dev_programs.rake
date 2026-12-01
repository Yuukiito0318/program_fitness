# Development-only helpers to change a program's sale status without the screens.
#
# Sellers normally use the screens (final check → sale start / suspend / resume / return to draft). These
# commands skip the seller conditions (age, training years, email, identity verification demo) for quick local
# checks, but keep the same rules for content: missing items block publishing, and a program with buyers
# (demo orders) cannot be returned to draft. Every change is recorded as a "dev_command" status event.
# Do not use in production (aborts outside development).
#
#   ruby bin/rails dev:publish_program ID=1     # 下書き・販売停止中 → 販売中
#   ruby bin/rails dev:unpublish_program ID=1   # 販売中・販売停止中 → 下書き（購入者0人のときだけ）
namespace :dev do
  def dev_only!
    abort "このタスクは開発環境専用です。" unless Rails.env.development?
  end

  desc "Publish (start / resume sale of) a program for local testing (development only)"
  task publish_program: :environment do
    dev_only!
    program = Program.find_by(id: ENV["ID"]) or abort "ID=<プログラムID> を指定してください。"
    abort "すでに販売中です: ##{program.id} #{program.title}" if program.published?
    abort "運営停止中のプログラムは変更できません（運営画面で解除してください）: ##{program.id}" if program.admin_suspended?
    if program.missing_items.any?
      abort "未入力の項目があるため公開できません: #{program.missing_items.join('、')}"
    end

    program.change_status_by_dev_command!("published", published_at: program.published_at || Time.current)
    puts "販売中にしました: ##{program.id} #{program.title}"
  end

  desc "Return a program on sale / suspended to draft (development only; refused if it has buyers)"
  task unpublish_program: :environment do
    dev_only!
    program = Program.find_by(id: ENV["ID"]) or abort "ID=<プログラムID> を指定してください。"
    abort "すでに下書きです: ##{program.id} #{program.title}" if program.draft?
    abort "運営停止中のプログラムは変更できません（運営画面で解除してください）: ##{program.id}" if program.admin_suspended?
    abort "購入者（デモ注文）がいるため、下書きに戻せません: ##{program.id} #{program.title}" if program.has_buyers?

    program.change_status_by_dev_command!("draft", published_at: nil)
    puts "下書きに戻しました: ##{program.id} #{program.title}"
  end
end
