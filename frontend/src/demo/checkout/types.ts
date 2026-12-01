// Types for the checkout DEMO. The screen state below lives only in memory; when the purchase completes,
// only the program id and the payment method are sent to create the demo order (see demoOrderApi.ts).

export type DemoMethod = 'card' | 'konbini'

export const KONBINI_STORES = [
  { id: 'familymart', name: 'ファミリーマート' },
  { id: 'lawson', name: 'ローソン' },
  { id: 'ministop', name: 'ミニストップ' },
  { id: 'seicomart', name: 'セイコーマート' },
] as const

export type KonbiniStoreId = (typeof KONBINI_STORES)[number]['id']

/**
 * The order shown on the completion screen. Holds no card or bank details.
 * status: card_paid = カード決済完了 / awaiting_payment = コンビニ支払い待ち / konbini_paid = コンビニ支払い完了
 * number: the order number returned by the server once the demo order is saved (null before / if refused).
 * The konbini "awaiting payment" state exists only in this screen (it disappears on reload).
 */
export type DemoOrder = {
  number: string | null
  method: DemoMethod
  status: 'card_paid' | 'awaiting_payment' | 'konbini_paid'
  createdAt: Date
  paidAt: Date | null
  konbini?: { storeId: KonbiniStoreId; paymentNumber: string; confirmationNumber: string; deadline: Date }
}
