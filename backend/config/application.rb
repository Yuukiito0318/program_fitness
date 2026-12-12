require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Japanese service: dates such as "today" (used for age calculation) follow Japan time.
    # Database timestamps are still stored in UTC.
    config.time_zone = "Tokyo"

    # 退会者の個人情報・トレーニングメモの保存期間（W7）。この期間を過ぎると WithdrawnUserPurge が個人情報を消し、
    # メモを削除する（W8）。The single setting for the retention period. The legally required period is not confirmed
    # yet (README: 要確認). Tests change it to check that the purge follows it.
    config.x.withdrawn_user_retention_period = 1.year

    # 販売者への週次の支払い（PayoutSchedule）の区切り。仕様で決まっていないための仮の値（README: 仮定）。
    # The single setting: the first day of the week, and how many days after the last day the week is paid.
    config.x.payout.week_starts_on = :monday
    config.x.payout.days_after_week_end = 5

    # ホームのおすすめプログラム（Program.recommended）: レビューがこの件数以上ある販売中のプログラムを、この件数まで表示する。
    # The single setting for both numbers.
    config.x.recommended_programs.min_reviews = 3
    config.x.recommended_programs.limit = 6

    config.i18n.default_locale = :ja
    config.i18n.available_locales = %i[ja en]
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # The login session is kept in a signed HttpOnly cookie, so add cookie support back.
    config.middleware.use ActionDispatch::Cookies
  end
end
