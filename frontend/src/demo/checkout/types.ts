// Types for the checkout DEMO. Demo orders live only in memory and are never sent or stored.

export type DemoMethod = 'card' | 'konbini'

export const KONBINI_STORES = [
  { id: 'familymart', name: 'ファミリーマート' },
  { id: 'lawson', name: 'ローソン' },
  { id: 'ministop', name: 'ミニストップ' },
  { id: 'seicomart', name: 'セイコーマート' },
] as const

export type KonbiniStoreId = (typeof KONBINI_STORES)[number]['id']

/**
 * A demo order. Holds no card or bank details: only what the completion screen needs.
 * status: card_paid = カード決済完了 / awaiting_payment = コンビニ支払い待ち / konbini_paid = コンビニ支払い完了
 */
export type DemoOrder = {
  number: string
  method: DemoMethod
  status: 'card_paid' | 'awaiting_payment' | 'konbini_paid'
  createdAt: Date
  paidAt: Date | null
  konbini?: { storeId: KonbiniStoreId; paymentNumber: string; confirmationNumber: string; deadline: Date }
}
