# 4-2 運営ダッシュボードの集計（表で表示。グラフは作らない）. Days and months are counted in Japan time
# (config.time_zone = "Tokyo"): a user who registers at 23:59 JST on the 1st counts on the 1st.
#
#   DashboardStats.new(unit: "day" | "month", from: Date, to: Date)
#
# - users: per day / month — 新規登録数 (registered in the period), 総登録数 (registered by the end of the period,
#   including withdrawn users), 停止数 (account suspensions that started in the period).
# - transactions (demo orders, by purchase time): 販売数 (= 購入数: one order is one purchase), 売上 (sale prices) and
#   運営手数料 (8%, rounded down) — refunded orders count as 0, the same as 決済・売上・支払い — and the number of orders in
#   each payment state of 段階3 (未払い / 保留 / 返金完了 / 支払済み（デモ）).
# - payments: orders by payment method, refund under review / refunded. There is no real payment, so 未払い・失敗 of
#   the spec do not exist (every demo order is a completed payment); the screen says so.
# Limits (assumption): up to MAX_DAYS days by day, MAX_MONTHS months by month.
class DashboardStats
  UNITS = %w[day month].freeze
  MAX_DAYS = 92
  MAX_MONTHS = 24
  DEFAULT_DAYS = 14
  DEFAULT_MONTHS = 6

  attr_reader :unit, :from, :to

  # Reads unit / from / to from request parameters (day: YYYY-MM-DD, month: YYYY-MM). Wrong or missing values fall
  # back to the default period; a too long period is shortened from the start. Returns [stats, notice or nil].
  def self.from_params(params, today: Date.current)
    unit = UNITS.include?(params[:unit]) ? params[:unit] : "day"
    if unit == "day"
      to = parse_day(params[:to]) || today
      from = parse_day(params[:from]) || (to - (DEFAULT_DAYS - 1))
    else
      to = parse_month(params[:to]) || today.beginning_of_month
      from = parse_month(params[:from]) || (to << (DEFAULT_MONTHS - 1))
    end
    from, to = to, from if from > to
    notice = nil
    if unit == "day" && (to - from).to_i + 1 > MAX_DAYS
      from = to - (MAX_DAYS - 1)
      notice = "日別は最大#{MAX_DAYS}日です。終わりの日から#{MAX_DAYS}日分を表示しています。"
    elsif unit == "month" && months_between(from, to) > MAX_MONTHS
      from = to << (MAX_MONTHS - 1)
      notice = "月別は最大#{MAX_MONTHS}か月です。終わりの月から#{MAX_MONTHS}か月分を表示しています。"
    end
    [ new(unit: unit, from: from, to: to), notice ]
  end

  def self.parse_day(value)
    Date.iso8601(value.to_s) if value.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)
  rescue Date::Error
    nil
  end

  def self.parse_month(value)
    Date.iso8601("#{value}-01") if value.to_s.match?(/\A\d{4}-\d{2}\z/)
  rescue Date::Error
    nil
  end

  def self.months_between(from, to) = (to.year - from.year) * 12 + (to.month - from.month) + 1

  def initialize(unit:, from:, to:)
    @unit = unit
    @from = unit == "month" ? from.beginning_of_month : from
    @to = unit == "month" ? to.beginning_of_month : to
  end

  # Start of each period (Date), oldest first
  def periods
    @periods ||= if unit == "day"
      (from..to).to_a
    else
      (0...self.class.months_between(from, to)).map { |i| from >> i }
    end
  end

  def range = start_time...end_time
  def start_time = from.in_time_zone.beginning_of_day
  def end_time = (unit == "day" ? to + 1 : to >> 1).in_time_zone.beginning_of_day

  def period_key(time)
    date = time.in_time_zone.to_date
    unit == "day" ? date : date.beginning_of_month
  end

  def label(date) = unit == "day" ? date.iso8601 : date.strftime("%Y-%m")

  def users
    registered = count_by_period(User.where(created_at: range).pluck(:created_at))
    suspended = count_by_period(AccountSuspension.where(starts_at: range).pluck(:starts_at))
    total = User.where(created_at: ...start_time).count
    rows = periods.map do |p|
      total += registered[p]
      { period: label(p), new_users: registered[p], total_users: total, suspensions: suspended[p] }
    end
    { rows: rows, totals: { new_users: rows.sum { |r| r[:new_users] }, suspensions: rows.sum { |r| r[:suspensions] },
                            total_users: total } }
  end

  def transactions
    orders = orders_in_range.includes(:refund_request).to_a
    states = payout_states
    rows = periods.map do |p|
      list = orders.select { |o| period_key(o.purchased_at) == p }
      transaction_row(label(p), list, states)
    end
    { rows: rows, totals: transaction_row("合計", orders, states) }
  end

  def payments
    orders = orders_in_range.includes(:refund_request).to_a
    {
      by_method: DemoProgramAccess::PAYMENT_METHODS.map do |key, label|
        { payment_method: key, label: label, count: orders.count { |o| o.payment_method == key } }
      end,
      completed: orders.size,
      refund_under_review: orders.count { |o| o.refund_request&.seller_reviewing? || o.refund_request&.operator_reviewing? },
      refunded: orders.count(&:refunded?)
    }
  end

  private
    def orders_in_range = DemoProgramAccess.listable.where(purchased_at: range)

    def count_by_period(times)
      counts = Hash.new(0)
      times.each { |t| counts[period_key(t)] += 1 }
      counts
    end

    # Order id => payment state (段階3), for the orders in the period
    def payout_states
      scope = orders_in_range
      DemoProgramAccess::PAYOUT_STATUS_LABELS.keys.each_with_object({}) do |status, map|
        scope.public_send(:"payout_#{status}").pluck(:id).each { |id| map[id] = status }
      end
    end

    def transaction_row(period, orders, states)
      kept = orders.reject(&:refunded?)
      payout = DemoProgramAccess::PAYOUT_STATUS_LABELS.keys.index_with { |s| orders.count { |o| states[o.id] == s } }
      { period: period, orders: orders.size, sales: kept.sum { |o| o.price.to_i }, platform_fee: kept.sum(&:platform_fee),
        refunded_orders: orders.size - kept.size, payout: payout }
    end
end
