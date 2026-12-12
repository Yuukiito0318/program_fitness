/** 売上・支払い（デモ）. Shared by the seller screen (/sales) and the operator screens (/admin/sales). */

export type PayoutStatus = 'unpaid' | 'held' | 'refunded' | 'paid'

export const PAYOUT_STATUS_LABELS: Record<PayoutStatus, string> = {
  unpaid: '未払い',
  held: '保留（返金審査中）',
  refunded: '返金完了（支払いなし）',
  paid: '支払済み（デモ）',
}

export const PAYOUT_STATUS_BADGE: Record<PayoutStatus, string> = {
  unpaid: 'badge pending',
  held: 'badge ng',
  refunded: 'badge ng',
  paid: 'badge ok',
}

/** Shown on every sales / payment screen */
export const PAYOUT_DEMO_TITLE = 'デモのため、実際の支払いは行われません'
export const PAYMENT_FEE_NOTE =
  '売上分は、販売価格から運営手数料（8%・1円未満切り捨て）を差し引いた額です。決済手数料は未確定のため含めていません（実際の受取額は変わります）。'

/** GET /api/my/sales */
export type SalesOverview = {
  schedule: string
  summary: {
    seller_share_total: number
    held: number
    next_payment_date: string
    next_payment_amount: number
    later_amount: number
  }
  products: {
    program_id: number | null
    title: string
    status_label: string
    sold_count: number
    refunded_count: number
    seller_share: number
  }[]
  upcoming: { week_start: string; week_end: string; payment_date: string; orders_count: number; amount: number }[]
  payouts: { id: number; week_start: string; week_end: string; orders_count: number; amount: number; paid_at: string }[]
}

/** GET /api/my/sales/orders (no buyer information) */
export type SalesOrderList = {
  orders: {
    order_number: string
    purchased_at: string
    program_title: string
    price: number
    platform_fee: number
    seller_share: number
    payout_status: PayoutStatus
    payout_status_label: string
    paid_at: string | null
  }[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export const yen = (amount: number) => `${amount.toLocaleString('ja-JP')}円`

/** "2026-12-11" -> "2026/12/11" */
export const formatDay = (isoDate: string) => isoDate.replaceAll('-', '/')
