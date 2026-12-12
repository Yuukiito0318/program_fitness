// Demo purchases and refund requests (/api/my/purchases, /api/my/sales_refund_requests).
// Demo only: no payment or refund is processed and no card / bank information exists.

export type RefundStatus = 'seller_reviewing' | 'operator_reviewing' | 'rejected' | 'refunded'

export const REFUND_STATUS_LABELS: Record<RefundStatus, string> = {
  seller_reviewing: '販売者確認中',
  operator_reviewing: '運営審査中',
  rejected: '返金却下',
  refunded: '返金完了（デモ）',
}

export const REFUND_STATUS_BADGE: Record<RefundStatus, string> = {
  seller_reviewing: 'badge pending',
  operator_reviewing: 'badge pending',
  rejected: 'badge ng',
  refunded: 'badge ok',
}

// Same limit as the backend (RefundRequest::TEXT_MAX_LENGTH, provisional).
export const REFUND_TEXT_MAX_LENGTH = 1000

export type BuyerRefund = {
  id: number
  status: RefundStatus
  status_label: string
  requested_at: string
  reason: string
  exception: boolean
  decision: 'approved' | 'rejected' | null
  decided_at: string | null
  refunded_at: string | null
}

export type Purchase = {
  id: number
  order_number: string
  /** For reporting from the purchased view (null if the program was deleted) */
  program_id: number | null
  title: string
  /** D1: the genre at purchase time (older orders = 筋トレ) */
  genre: import('./program').ProgramGenre
  genre_label: string
  /** D7: the notice for diet / health (null for 筋トレ) */
  wellness_notice: string | null
  /** The seller at purchase time (nickname only). 「退会したユーザー」 after the seller withdrew (W5). */
  seller?: { nickname: string | null; withdrawn: boolean; /** Seller page; null when it is not shown */ public_id: string | null }
  price: number | null
  payment_method: 'card' | 'konbini'
  payment_method_label: string
  payment_status_label: string
  purchased_at: string
  access_kind: 'dev_demo'
  revoked: boolean
  viewable: boolean
  refund: {
    deadline_at: string
    window_open: boolean
    can_request: boolean
    request: BuyerRefund | null
  }
  /** Why the program cannot be viewed (null while viewable). The operator's suspension reason is never included. */
  view_blocked_reason: string | null
  /** Short review status (details: GET /api/my/purchases/:id/review) */
  review: { posted: boolean; can_post: boolean; code: string | null; message: string | null; available_on: string }
  /** Only in the detail response, and only while viewable */
  content?: {
    days: {
      name: string
      note: string | null
      /** D3 (absent in older orders) */
      meal_note?: string | null
      exercises: {
        key: string
        name: string
        sets: number | null
        reps: string | null
        weight: string | null
        rest: string | null
        note: string | null
        duration_minutes?: number | null
        distance_km?: number | null
      }[]
    }[]
  }
  watermark?: { nickname: string | null; order_suffix: string }
}

export type SellerRefundRequest = {
  id: number
  status: RefundStatus
  status_label: string
  order_number: string
  program_title: string
  price: number | null
  purchased_at: string
  requested_at: string
  seller_deadline_at: string
  seller_deadline_passed: boolean
  can_respond: boolean
  responded: boolean
  direct_review: boolean
  exception: boolean
  decision: 'approved' | 'rejected' | null
  decided_at: string | null
  /** Detail only */
  reason?: string
  seller_opinion?: string | null
  seller_responded_at?: string | null
}

/** "あと 5時間12分" / "期限切れ" relative to now. */
export function remainingText(iso: string, now = Date.now()): string {
  const ms = new Date(iso).getTime() - now
  // The deadline instant itself is still within the window (same rule as the server).
  if (ms < 0) return '期限切れ'
  const minutes = Math.floor(ms / 60000)
  const days = Math.floor(minutes / 1440)
  const hours = Math.floor((minutes % 1440) / 60)
  const mins = minutes % 60
  if (days > 0) return `あと${days}日${hours}時間`
  if (hours > 0) return `あと${hours}時間${mins}分`
  return `あと${mins}分`
}

export function decisionText(decision: BuyerRefund['decision']): string {
  if (decision === 'approved') return '承認（返金完了・デモ）'
  if (decision === 'rejected') return '却下'
  return '未判断'
}
