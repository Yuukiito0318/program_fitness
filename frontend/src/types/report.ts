// Reports (通報). Same categories and limits as the backend (Report model).

export const REPORT_REASONS = {
  inappropriate: '不適切な内容',
  dangerous: '危険なトレーニング内容',
  misleading: '虚偽・誤解を招く内容',
  copyright: '無断転載・著作権の侵害',
  harassment: '嫌がらせ・誹謗中傷',
  spam: 'スパム・宣伝',
  other: 'その他',
} as const

export type ReportReason = keyof typeof REPORT_REASONS

export const REPORT_DETAIL_MAX = 1000

/**
 * What is reported. Users are reported through a clue (R5): the seller of a program or the author of a review,
 * so no user id is ever needed on the screen.
 */
export type ReportTarget =
  | { target_kind: 'program'; program_id: number }
  | { target_kind: 'review'; review_id: number }
  | { target_kind: 'user'; context: 'program_seller'; program_id: number }
  | { target_kind: 'user'; context: 'review_author'; review_id: number }

/** The reporter's own report (R7: status label only, never the outcome or operator notes). */
export type MyReport = {
  id: number
  target_kind: 'program' | 'review' | 'user'
  target_kind_label: string
  target_label: string
  reason_label: string
  created_at: string
  /** 受付済み / 対応中 / 対応を終えました */
  status_label: string
}

export type ReportStatus = 'open' | 'in_progress' | 'resolved' | 'no_action'

export const REPORT_STATUS_LABELS: Record<ReportStatus, string> = {
  open: '未対応',
  in_progress: '対応中',
  resolved: '対応済み',
  no_action: '対応不要',
}

export const REPORT_STATUS_BADGE: Record<ReportStatus, string> = {
  open: 'badge ng',
  in_progress: 'badge pending',
  resolved: 'badge ok',
  no_action: 'badge ok',
}
