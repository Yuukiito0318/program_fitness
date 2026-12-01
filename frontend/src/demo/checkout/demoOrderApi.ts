// Creates the demo order when the checkout DEMO completes (development / test only on the server).
//
// The request body contains ONLY the program id and the payment method label ("card" / "konbini").
// Card number, expiry, security code, card holder, bank details and any other input of the demo screens
// are never part of it. The price and the purchase time are decided by the server.
import { api, ApiError } from '../../lib/api'
import type { DemoMethod } from './types'

export type SavedDemoOrder = {
  purchase_id: number
  order_number: string
  purchased_at: string
  price: number | null
  payment_method: DemoMethod
  payment_method_label: string
}

/** Why no order was created (shown on the completion screen). */
export type DemoOrderRefusal = {
  message: string
  /** email_not_verified / purchase_requirements_not_met / own_program / konbini_unavailable / already_purchased / … */
  code: string | null
  /** For already_purchased: the existing demo order */
  purchaseId: number | null
}

export type DemoOrderSave =
  | { status: 'idle' }
  | { status: 'saving' }
  | { status: 'saved'; order: SavedDemoOrder }
  | { status: 'refused'; refusal: DemoOrderRefusal }

export async function createDemoOrder(programId: number, method: DemoMethod): Promise<SavedDemoOrder> {
  const body = { demo_order: { program_id: programId, payment_method: method } }
  const data = await api.post<{ order: SavedDemoOrder }>('/api/my/demo_orders', body)
  return data.order
}

export function refusalFrom(error: unknown): DemoOrderRefusal {
  if (error instanceof ApiError) {
    const code = typeof error.payload.code === 'string' ? error.payload.code : null
    const purchaseId = typeof error.payload.purchase_id === 'number' ? error.payload.purchase_id : null
    return { message: error.message, code, purchaseId }
  }
  return { message: '注文を保存できませんでした。', code: null, purchaseId: null }
}
