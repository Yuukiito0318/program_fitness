# 週次の支払いの区切り（仮定。追補4章の要確認8：締め日・支払曜日は未決定）. All dates are in Japan time.
#
# The single place that decides which week an order belongs to and when that week is paid. Settings:
# config.x.payout (config/application.rb): week_starts_on, days_after_week_end.
# With the current values: Monday–Sunday, paid on the following Friday (so the 72-hour refund window of every order
# in the week has already closed on the payment day).
module PayoutSchedule
  ZONE = "Asia/Tokyo".freeze

  module_function

  def settings = Rails.application.config.x.payout

  def today = Time.current.in_time_zone(ZONE).to_date

  def week_start(time) = time.in_time_zone(ZONE).to_date.beginning_of_week(settings.week_starts_on)

  def week_end(week_start) = week_start + 6

  # The day from which the week's payment can be recorded.
  def payment_date(week_start) = week_end(week_start) + settings.days_after_week_end

  def due?(week_start) = today >= payment_date(week_start)

  # Purchases in [start of the first day, start of the next week)
  def time_range(week_start)
    week_start.in_time_zone(ZONE)...(week_start + 7).in_time_zone(ZONE)
  end

  # The next payment day, today included.
  def next_payment_date
    week = week_start(Time.current)
    week -= 7 while payment_date(week - 7) >= today
    payment_date(week)
  end

  def description
    last = week_end(Date.current.beginning_of_week(settings.week_starts_on))
    days = I18n.t("date.day_names")
    "#{days[(last + 1).wday]}から#{days[last.wday]}までの購入分を、締めの#{settings.days_after_week_end}日後（#{days[(last + settings.days_after_week_end).wday]}）以降に支払い"
  end
end
