// Types for the admin (operator) screens. Mirrors /api/admin/*.

export type AdminAccount = {
  id: number
  name: string
  email_address: string
  personal_info_access: boolean
  /** Can suspend / unsuspend users */
  user_management_access: boolean
  /** Can create / edit / publish / unpublish news */
  news_management_access: boolean
  /** Can reply / change status / assign / add notes to inquiries */
  inquiry_management_access: boolean
  /** Can view refund requests (true also for operators with the decision permission) */
  refund_view_access: boolean
  /** Can approve / reject refund requests and register 72h-exception requests */
  refund_decision_access: boolean
}

type RefundUserRef = { id: number; nickname: string | null; email_address?: string }

export type AdminRefundSummary = {
  id: number
  status: import('../types/refund').RefundStatus
  status_label: string
  /** Seller deadline passed without a response: the operator reviews directly */
  direct_review: boolean
  exception: boolean
  order_number: string
  program_title: string
  price: number | null
  buyer: RefundUserRef | null
  seller: RefundUserRef | null
  purchased_at: string
  requested_at: string
  seller_deadline_at: string
  responded: boolean
  decision: 'approved' | 'rejected' | null
  decided_at: string | null
}

export type AdminRefundDetail = AdminRefundSummary & {
  program_id: number | null
  payment_method_label: string
  purchase_deadline_at: string
  within_purchase_window: boolean
  viewing_blocked: boolean
  reason: string
  exception_reason: string | null
  exception_by: string | null
  seller_opinion: string | null
  seller_responded_at: string | null
  seller_deadline_passed: boolean
  decision_reason: string | null
  decided_by: string | null
  refunded_at: string | null
  /** The request is in a state that can be decided now */
  decidable: boolean
  /** The current operator has the decision permission */
  can_decide: boolean
  personal_info_visible: boolean
  events: { id: number; action: string; action_label: string; actor: string; created_at: string }[]
}

/** viewable / blocked during a refund review / blocked after a refund / revoked (development demo access) */
export type OrderViewingState = 'viewable' | 'blocked_refund_review' | 'blocked_refunded' | 'revoked'

export const ORDER_VIEWING_LABELS: Record<OrderViewingState, string> = {
  viewable: '閲覧可',
  blocked_refund_review: '返金審査中のため停止',
  blocked_refunded: '返金完了で停止',
  revoked: '取り消し済み',
}

/** Demo order (購入・販売履歴). Only the sale price is returned: no platform fee / seller share. */
export type AdminOrderSummary = {
  id: number
  order_number: string
  purchased_at: string
  program_title: string
  buyer: RefundUserRef | null
  seller: RefundUserRef | null
  price: number | null
  payment_method: 'card' | 'konbini'
  payment_method_label: string
  /** id is returned only to operators who may view refund requests */
  refund: { id?: number; status: import('../types/refund').RefundStatus; status_label: string; requested_at: string } | null
  viewing_state: OrderViewingState
}

export type AdminOrderDetail = AdminOrderSummary & {
  program: {
    id: number | null
    deleted: boolean
    title: string
    category: import('../types/program').ProgramCategory | null
    /** Missing (undefined) for demo orders created before these were added to the snapshot */
    duration_value?: number | null
    duration_unit?: import('../types/program').DurationUnit | null
    split_method?: string | null
    days_count: number
    exercises_count: number
  }
  personal_info_visible: boolean
  can_view_refunds: boolean
}

export type AdminOrderListResponse = {
  orders: AdminOrderSummary[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type AdminRefundListResponse = {
  refund_requests: AdminRefundSummary[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

type InquiryUserRef = { id: number; nickname: string | null; suspended: boolean; email_address?: string }

export type AdminInquirySummary = {
  id: number
  /** member = sent while logged in / guest = no-login contact form */
  source: 'member' | 'guest'
  category: import('../types/inquiry').InquiryCategory
  subject: string
  status: import('../types/inquiry').InquiryStatus
  user: InquiryUserRef | null
  contact_name: string | null
  /** Only for operators with personal info access */
  contact_email?: string | null
  /** Registered account with the same email as a guest inquiry (operators only) */
  matched_user: InquiryUserRef | null
  assigned_admin: { id: number; name: string } | null
  created_at: string
  last_message_at: string
}

export type AdminInquiryDetail = AdminInquirySummary & {
  expected_reply_on: string | null
  messages: { id: number; from: 'user' | 'admin'; admin_name: string | null; body: string; created_at: string }[]
  notes: { id: number; admin_name: string; body: string; created_at: string }[]
  events: { id: number; action: string; action_label: string; actor: string; data: Record<string, unknown>; created_at: string }[]
  personal_info_visible: boolean
}

export type AdminInquiryListResponse = {
  inquiries: AdminInquirySummary[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type AccountStatus = 'active' | 'suspended'

export const ACCOUNT_STATUS_LABELS: Record<AccountStatus, string> = {
  active: '利用中',
  suspended: '停止中',
}

export type AdminUserRow = {
  id: number
  nickname: string | null
  registered_at: string
  email_verified: boolean
  training_years: number
  seller_requirements_met: boolean
  status: AccountStatus
  /** Only for operators with personal info access */
  email_address?: string
}

export type Suspension = {
  id: number
  /** Sent to the user in the notification email (null for suspensions made before this field existed) */
  user_reason: string | null
  /** Operators only — never emailed */
  internal_note: string | null
  starts_at: string
  ends_at: string | null
  suspended_by: string
  lifted_at: string | null
  lifted_by: string | null
  lift_reason: string | null
  in_effect: boolean
}

export type AdminUserDetail = AdminUserRow & {
  bio: string | null
  training_started_on: string
  seller_requirements: {
    age: { required: number; met: boolean }
    training_years: { required: number; met: boolean }
    identity_verification: { status: string }
  }
  programs: { total: number; published: number; draft: number }
  active_suspension: Suspension | null
  suspensions: Suspension[]
  personal_info_visible: boolean
  /** Whether the current operator may suspend / unsuspend */
  can_manage: boolean
  /** Only for operators with personal info access */
  birth_date?: string
  age?: number
}

export type AdminUserListResponse = {
  users: AdminUserRow[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type NewsStatus = 'draft' | 'published'

export const NEWS_STATUS_LABELS: Record<NewsStatus, string> = {
  draft: '非公開',
  published: '公開中',
}

export type AdminNews = {
  id: number
  title: string
  category: import('../types/news').NewsCategory
  status: NewsStatus
  published_at: string | null
  /** Content edited after the first publish (shown to users as the update date) */
  content_updated_at: string | null
  created_at: string
  updated_at: string
  created_by: string
  updated_by: string
  /** Whether the current operator has the news management permission */
  can_manage: boolean
  /** Only in detail responses */
  body?: string
}

export type AdminNewsListResponse = {
  articles: AdminNews[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type AdminDashboard = {
  users: { total: number; suspended: number; new_last_7_days: number }
  /** Only for operators with the inquiry management permission */
  inquiries?: { open: number; in_progress: number }
  /** Only for operators who may view refund requests */
  refunds?: { awaiting_operator: number; awaiting_seller: number }
}
