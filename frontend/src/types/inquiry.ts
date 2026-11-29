// Inquiry types shared by the user screens (/api/my/inquiries) and the admin screens (/api/admin/inquiries).

export type InquiryCategory = 'account' | 'program' | 'purchase' | 'training_log' | 'bug' | 'other'
export type InquiryStatus = 'open' | 'in_progress' | 'resolved'

// Confirmed list (same as the backend Inquiry::CATEGORIES).
export const INQUIRY_CATEGORY_LABELS: Record<InquiryCategory, string> = {
  account: 'アカウント・ログイン',
  program: 'プログラム',
  purchase: '購入・返金',
  training_log: 'トレーニング記録',
  bug: '不具合',
  other: 'その他',
}

// Policy 6: shown to users as a guideline, not a promise.
export const INQUIRY_REPLY_GUIDE = '回答は3営業日以内を目安にしています（内容によってはお時間をいただく場合があります）。'

// Spec wording: 未対応・対応中・対応済み
export const INQUIRY_STATUS_LABELS: Record<InquiryStatus, string> = {
  open: '未対応',
  in_progress: '対応中',
  resolved: '対応済み',
}

export const INQUIRY_STATUS_BADGE: Record<InquiryStatus, string> = {
  open: 'badge ng',
  in_progress: 'badge pending',
  resolved: 'badge ok',
}

export type InquirySummary = {
  id: number
  category: InquiryCategory
  subject: string
  status: InquiryStatus
  created_at: string
  last_message_at: string
}

/** What the user sees: no internal notes, no assigned operator, no operator names. */
export type InquiryDetail = InquirySummary & {
  expected_reply_on: string | null
  messages: { id: number; from: 'user' | 'admin'; body: string; created_at: string }[]
}

export function formatInquiryDateTime(iso: string): string {
  const d = new Date(iso)
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}/${pad(d.getMonth() + 1)}/${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

export function formatYmd(ymd: string): string {
  const [y, m, d] = ymd.split('-').map(Number)
  return `${y}年${m}月${d}日`
}
