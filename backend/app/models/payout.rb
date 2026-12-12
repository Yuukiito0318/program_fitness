# 販売者への支払い（デモ）の記録. Nothing is transferred: the operator records that a week's sales of one seller were paid.
#
# Which orders are paid: the seller's demo orders purchased in that week that are 未払い (DemoProgramAccess.payout_unpaid:
# not paid yet, no refund request under review, not refunded). An order released from a hold after its week was already
# recorded becomes unpaid again in the same week and can be recorded as a second payment of that week.
class Payout < ApplicationRecord
  # The payment cannot be recorded (already paid, changed meanwhile, before the payment day): HTTP 409.
  class NotPayable < StandardError; end

  PER_PAGE = 20

  belongs_to :seller, class_name: "User"
  belongs_to :recorded_by, class_name: "AdminUser"
  has_many :items, class_name: "PayoutItem", dependent: :restrict_with_exception

  # Weekly totals per seller still to be paid, oldest week first. orders are 未払い only.
  Target = Data.define(:seller, :week_start, :orders) do
    def amount = orders.sum(&:seller_share)
    def due? = PayoutSchedule.due?(week_start)
  end

  def self.targets
    orders = DemoProgramAccess.listable.payout_unpaid.where.not(seller_id: nil).includes(:seller, :refund_request, :payout_item)
    groups = orders.group_by { |o| [ PayoutSchedule.week_start(o.purchased_at), o.seller_id ] }
    groups.sort.map { |(week_start, _), list| Target.new(seller: list.first.seller, week_start: week_start, orders: list) }
  end

  # order_ids: the orders the operator saw on the screen. If the payable orders are different now (already recorded, a
  # refund requested meanwhile…), nothing is recorded.
  def self.record!(admin:, seller:, week_start:, order_ids:)
    unless PayoutSchedule.week_start(week_start.in_time_zone(PayoutSchedule::ZONE)) == week_start
      raise NotPayable, "週の指定が正しくありません。"
    end
    unless PayoutSchedule.due?(week_start)
      raise NotPayable, "支払日（#{I18n.l(PayoutSchedule.payment_date(week_start))}）より前のため、記録できません。"
    end

    transaction do
      scope = DemoProgramAccess.listable.where(seller_id: seller.id, purchased_at: PayoutSchedule.time_range(week_start))
      # Locks the orders (a refund request locks the same rows), then reads which of them are payable.
      scope.order(:id).lock.pluck(:id)
      orders = scope.payout_unpaid.order(:id).to_a
      raise NotPayable, "支払いの対象の注文がありません。すでに支払済みとして記録された可能性があります。" if orders.empty?
      if orders.map(&:id) != order_ids.map(&:to_i).sort
        raise NotPayable, "支払いの対象の注文が変わりました。画面を読み込み直して、内容を確認してください。"
      end

      payout = create!(seller: seller, recorded_by: admin, week_start: week_start, week_end: PayoutSchedule.week_end(week_start),
                       amount: orders.sum(&:seller_share), orders_count: orders.size, paid_at: Time.current)
      orders.each do |o|
        payout.items.create!(demo_program_access: o, price: o.price.to_i, platform_fee: o.platform_fee, seller_amount: o.seller_share)
      end
      payout
    end
  rescue ActiveRecord::RecordNotUnique
    raise NotPayable, "すでに支払済みとして記録されています（二重に記録することはできません）。"
  end
end
