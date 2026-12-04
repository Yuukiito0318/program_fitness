// Reviews (/api/my/purchases/:id/review, /api/programs/:id/reviews). Same limits as the backend (Review model).

export const REVIEW_BODY_MAX = 700
export const RATING_VALUES = [1, 2, 3, 4, 5] as const

export type OwnReview = {
  id: number
  rating: number
  body: string
  created_at: string
  edited: boolean
  edited_at: string | null
  status: ReviewStatus
}

export type ReviewStatus = 'visible' | 'deleted_by_author' | 'removed' | 'hidden_refunded'

export const REVIEW_STATUS_LABELS: Record<ReviewStatus, string> = {
  visible: '表示中',
  deleted_by_author: '本人が削除',
  removed: '運営が削除',
  hidden_refunded: '返金完了のため非表示',
}

export const REVIEW_STATUS_BADGE: Record<ReviewStatus, string> = {
  visible: 'badge ok',
  deleted_by_author: 'badge pending',
  removed: 'badge ng',
  hidden_refunded: 'badge pending',
}

/** Whether the author may post now, why not, and the posting date (V1: date-based, Japan time). */
export type ReviewState = {
  can_post: boolean
  /** not_yet / already_reviewed / removed_by_admin / refund_review / refunded / revoked / not_available */
  code: string | null
  message: string | null
  available_at: string
  available_on: string
  review: OwnReview | null
  can_edit: boolean
  edit_blocked_message: string | null
  can_delete: boolean
}

export type PublicReview = {
  id: number
  rating: number
  body: string
  /** 「退会したユーザー」 when the author withdrew (W6) */
  nickname: string | null
  author_withdrawn?: boolean
  created_at: string
  edited: boolean
  edited_at: string | null
}

export type PublicReviewList = {
  summary: { count: number; average: number | null }
  reviews: PublicReview[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

/** "2026-11-11" -> "11月11日" */
export function formatMonthDay(isoDate: string): string {
  const [, m, d] = isoDate.split('-').map(Number)
  return `${m}月${d}日`
}
