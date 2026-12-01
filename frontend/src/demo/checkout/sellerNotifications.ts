import type { DemoOrder } from './types'

export type DemoSellerNotification = { title: string; body: string; at: Date; kind: 'purchase' | 'payment' }

/**
 * What the seller would be notified of, derived from the demo order's current state (nothing is stored).
 * Production design: notify the seller only after a card payment succeeds, or after a konbini payment is
 * confirmed — never at "payment number issued". No buyer information (nickname, email, card, bank) is included.
 */
export function sellerNotificationsFor(order: DemoOrder): DemoSellerNotification[] {
  // No demo order was saved (refused or not yet saved): nothing to notify.
  if (!order.number) return []
  if (order.status === 'card_paid' && order.paidAt) {
    return [{ kind: 'purchase', title: 'プログラムが購入されました', body: 'クレジットカード決済で購入が完了しました。', at: order.paidAt }]
  }
  if (order.status === 'konbini_paid' && order.paidAt) {
    return [{ kind: 'payment', title: 'コンビニ決済の支払いが完了しました', body: '購入者のコンビニでの支払いが確認され、購入が完了しました。', at: order.paidAt }]
  }
  return []
}
