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
  /** Can export the operator lists as CSV (4-1) */
  csv_export_access: boolean
  /** Can record payments to sellers (demo) */
  payout_management_access: boolean
  /** Can invite operators, change permissions, disable / enable them and read the audit log (A1) */
  operator_management_access: boolean
}

export type AdminSalesUserRef = { id: number; nickname: string | null; email_address?: string | null }

/** 決済・売上・支払い: orders (GET /api/admin/sales) */
export type AdminSalesResponse = {
  orders: {
    id: number
    order_number: string
    purchased_at: string
    program_title: string
    seller: AdminSalesUserRef | null
    payment_method_label: string
    price: number
    platform_fee: number
    seller_share: number
    payout_status: import('../types/sales').PayoutStatus
    payout_status_label: string
    paid_at: string | null
    refunded_after_payment: boolean
  }[]
  totals: { price: number; platform_fee: number; seller_share: number }
  total: number
  page: number
  per_page: number
  total_pages: number
}

export type AdminPayoutTarget = {
  seller: AdminSalesUserRef
  week_start: string
  week_end: string
  payment_date: string
  /** The payment day has come, so it can be recorded */
  due: boolean
  amount: number
  order_ids: number[]
}

/** 決済・売上・支払い: weekly payments (GET /api/admin/payouts) */
export type AdminPayoutsResponse = {
  schedule: string
  can_record: boolean
  targets: AdminPayoutTarget[]
  payouts: {
    id: number
    seller: AdminSalesUserRef
    week_start: string
    week_end: string
    orders_count: number
    amount: number
    paid_at: string
    recorded_by: string
  }[]
  total: number
  page: number
  per_page: number
  total_pages: number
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
export type OrderViewingState = 'viewable' | 'blocked_refund_review' | 'blocked_refunded' | 'blocked_admin_suspended' | 'revoked'

export const ORDER_VIEWING_LABELS: Record<OrderViewingState, string> = {
  viewable: '閲覧可',
  blocked_refund_review: '返金審査中のため停止',
  blocked_refunded: '返金完了で停止',
  blocked_admin_suspended: '運営の販売停止のため停止',
  revoked: '取り消し済み',
}

type ReportUserRef = { id: number; nickname: string | null; suspended: boolean; email_address?: string }

/** Operator report management (GET /api/admin/reports). */
export type AdminReportSummary = {
  id: number
  status: import('../types/report').ReportStatus
  status_label: string
  target_kind: 'program' | 'review' | 'user'
  target_kind_label: string
  /** For user reports: プログラムの販売者 / レビューの投稿者 */
  context_label: string | null
  target_label: string
  reason_category: import('../types/report').ReportReason
  reason_label: string
  reporter: ReportUserRef
  reported_user: ReportUserRef
  created_at: string
}

export type AdminReportDetail = AdminReportSummary & {
  detail: string
  source_url: string | null
  /** Target content at report time */
  snapshot: Record<string, string | number | boolean | null>
  current_state: { label: string; program_id?: number | null; review_id?: number | null; user_id?: number }
  program_id: number | null
  review_id: number | null
  other_reports: { total: number; active: number }
  next_statuses: import('../types/report').ReportStatus[]
  history: { from: import('../types/report').ReportStatus; to: import('../types/report').ReportStatus; note: string | null; admin: string; created_at: string }[]
  personal_info_visible: boolean
}

export type AdminReportListResponse = {
  reports: AdminReportSummary[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

/** Operator product management (GET /api/admin/programs). Drafts are not listed. */
export type AdminProgramSummary = {
  id: number
  title: string
  status: import('../types/program').ProgramStatus
  status_label: string
  price: number | null
  /** ダイエット・健康系 D1 */
  genre: import('../types/program').ProgramGenre
  genre_label: string
  category: import('../types/program').ProgramCategory | null
  seller: RefundUserRef
  buyers_count: number
  created_at: string
  published_at: string | null
}

export type AdminProgramDetail = AdminProgramSummary & {
  description: string | null
  target_audience: string | null
  equipment: string | null
  duration_value: number | null
  duration_unit: import('../types/program').DurationUnit | null
  split_method: string | null
  days: { name: string; note: string | null; meal_note?: string | null; exercises: import('../types/program').ProgramExercise[] }[]
  can_suspend: boolean
  can_unsuspend: boolean
  /** 4-4: the current restriction (hide / stop / end) or null */
  restriction: 'hide' | 'stop' | 'end' | null
  restrictions: { kind: 'hide' | 'stop' | 'end'; label: string; buyers_can_view: boolean; releasable: boolean }[]
  history: { from: import('../types/program').ProgramStatus; to: import('../types/program').ProgramStatus; actor: string; reason: string | null; created_at: string }[]
  personal_info_visible: boolean
}

export type AdminProgramListResponse = {
  programs: AdminProgramSummary[]
  total: number
  page: number
  per_page: number
  total_pages: number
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
    /** D1: the purchase-time genre (older orders = training) */
    genre: import('../types/program').ProgramGenre
    genre_label: string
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

export type AdminReviewSummary = {
  id: number
  status: import('../types/review').ReviewStatus
  status_label: string
  rating: number
  body: string
  program_title: string
  author: RefundUserRef | null
  seller: RefundUserRef | null
  created_at: string
  edited_at: string | null
}

export type AdminReviewDetail = AdminReviewSummary & {
  program_id: number | null
  program_public: boolean
  purchase_id: number
  order_number: string
  purchased_at: string
  refund_status_label: string | null
  deleted_by_author_at: string | null
  removed_at: string | null
  removed_by: string | null
  removal_reason: string | null
  /** Shown or hidden-by-refund (not deleted yet) */
  removable: boolean
  personal_info_visible: boolean
}

export type AdminReviewListResponse = {
  reviews: AdminReviewSummary[]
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

/** withdrawn = 退会済み（保存期間中）, erased = 退会済み（個人情報削除済み, W8） */
export type AccountStatus = 'active' | 'suspended' | 'withdrawn' | 'erased'

export const ACCOUNT_STATUS_LABELS: Record<AccountStatus, string> = {
  active: '利用中',
  suspended: '停止中',
  withdrawn: '退会済み',
  erased: '退会済み（個人情報削除済み）',
}

export const ACCOUNT_STATUS_BADGE: Record<AccountStatus, string> = {
  active: 'badge ok',
  suspended: 'badge ng',
  withdrawn: 'badge pending',
  erased: 'badge pending',
}

export type AdminUserRow = {
  id: number
  nickname: string | null
  registered_at: string
  email_verified: boolean
  /** null after the personal data was erased */
  training_years: number | null
  seller_requirements_met: boolean
  status: AccountStatus
  withdrawn_at: string | null
  /** Only for operators with personal info access (null after the personal data was erased) */
  email_address?: string | null
}

/** 退会の記録（W10） */
export type Withdrawal = {
  withdrawn_at: string
  kind: 'self' | 'admin'
  kind_label: string
  /** The operator's reason (admin only) */
  reason: string | null
  withdrawn_by: string | null
  personal_data_erasable_at: string
  personal_data_erased_at: string | null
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
  /** YYYY-MM; null after the personal data was erased */
  training_started_on: string | null
  withdrawal: Withdrawal | null
  /** Why the operator cannot withdraw the user now (W3: refund under review); empty when it can be done */
  withdrawal_blockers: string[]
  seller_requirements: {
    age: { required: number; met: boolean }
    training_years: { required: number; met: boolean }
    /** Same rule as the seller screens: unverified / verified_demo (development only) / not_available */
    identity_verification: { status: import('../types/program').IdentityVerificationStatus; verified_at: string | null }
  }
  programs: { total: number; published: number; suspended: number; admin_hidden: number; admin_suspended: number; admin_ended: number; draft: number }
  /** 通報状況: reports about the user / their programs / their reviews, and reports the user made */
  reports: {
    about_user: { total: number; open: number }
    about_programs: { total: number; open: number }
    about_reviews: { total: number; open: number }
    submitted: number
  }
  /** 4-3: which items the user changed and when (never the values) */
  change_history: { fields: string[]; labels: string[]; changed_at: string }[]
  active_suspension: Suspension | null
  suspensions: Suspension[]
  personal_info_visible: boolean
  /** Whether the current operator may suspend / unsuspend */
  can_manage: boolean
  /** Only for operators with personal info access */
  birth_date?: string | null
  age?: number | null
}

/** 運営者・権限の管理（A1-A7） */
export type OperatorStatus = 'invited' | 'active' | 'disabled'

export const OPERATOR_STATUS_LABELS: Record<OperatorStatus, string> = {
  invited: '招待中',
  active: '有効',
  disabled: '無効',
}

export const OPERATOR_STATUS_BADGE: Record<OperatorStatus, string> = {
  invited: 'badge pending',
  active: 'badge ok',
  disabled: 'badge ng',
}

export type PermissionDefinition = { key: string; label: string; description: string }

export type OperatorRow = {
  id: number
  name: string
  email_address: string
  status: OperatorStatus
  permissions: Record<string, boolean>
  last_login_at: string | null
  created_at: string
  myself: boolean
}

export type OperatorDetail = OperatorRow & {
  invited_by: string | null
  invitation_sent_at: string | null
  invitation_expires_at: string | null
  password_set_at: string | null
  disabled_at: string | null
  disabled_reason: string | null
  history: { id: number; action: string; action_label: string; at: string; by: string; reason: string | null }[]
  /** A5 / A6: why the operator management permission cannot be removed now (null = it can) */
  cannot_remove_management: string[] | null
  /** A5 / A6: why this operator cannot be disabled now (null = it can) */
  cannot_disable: string[] | null
  /** P3: why a password-reset email cannot be sent now (null = it can) */
  cannot_send_password_reset: string[] | null
  password_reset_sent_at: string | null
}

export type AuditLogRow = {
  id: number
  created_at: string
  admin_user: { id: number; name: string }
  action: string
  action_label: string
  target_type: string | null
  target_type_label: string | null
  target_id: number | null
  target_label: string | null
  target_path: string | null
}

export type AuditLogDetail = AuditLogRow & { metadata: Record<string, unknown>; ip_address: string | null }

export type AuditLogListResponse = {
  audit_logs: AuditLogRow[]
  total: number
  page: number
  per_page: number
  total_pages: number
  filter_options: {
    actions: { value: string; label: string }[]
    target_types: { value: string; label: string }[]
    admin_users: { value: number; label: string }[]
  }
}

export type AnnouncementAudience = 'all' | 'buyers' | 'sellers'

export const ANNOUNCEMENT_AUDIENCE_OPTIONS: { value: AnnouncementAudience; label: string; hint: string }[] = [
  { value: 'all', label: '全員', hint: '登録しているすべての利用者（配信後に登録した人も含む）' },
  { value: 'buyers', label: '購入したことがある人', hint: 'デモ注文をしたことがある人（返金済みも含む）。表示するときに判定します' },
  { value: 'sellers', label: '販売を始めたことがある人', hint: '販売を一度でも始めたことがある人（今は販売していない人も含む）。表示するときに判定します' },
]

/** お知らせ配信（N5-N7） */
export type AdminAnnouncement = {
  id: number
  title: string
  /** retracted = 配信取り消し済み（P7） */
  status: 'draft' | 'published' | 'retracted'
  status_label: string
  /** 4-5: 下書き・予約中・配信中・終了・取り消し済み（期間は表示するときに判定） */
  delivery_status: 'draft' | 'scheduled' | 'delivering' | 'ended' | 'retracted'
  delivery_status_label: string
  /** 4-5 配信対象: all = 全員 / buyers = 購入したことがある人 / sellers = 販売を始めたことがある人 */
  audience: AnnouncementAudience
  audience_label: string
  /** 配信開始（予約）・配信終了。null = 指定なし */
  starts_at: string | null
  ends_at: string | null
  retracted_at: string | null
  retracted_by: string | null
  retraction_reason: string | null
  published_at: string | null
  /** Title / body changed after publishing (shown to users as 「更新：日時」) */
  content_updated_at: string | null
  updated_at: string
  created_by: string
  updated_by: string
  /** Detail only */
  body?: string
}

export type AdminAnnouncementListResponse = {
  announcements: AdminAnnouncement[]
  total: number
  page: number
  per_page: number
  total_pages: number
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

export type DashboardTransactionRow = {
  period: string
  orders: number
  sales: number
  platform_fee: number
  refunded_orders: number
  payout: Record<'unpaid' | 'held' | 'refunded' | 'paid', number>
}

export type AdminDashboard = {
  users: { total: number; suspended: number; new_last_7_days: number }
  /** 4-2: the period of the tables (day: YYYY-MM-DD, month: YYYY-MM, Japan time) */
  period: { unit: 'day' | 'month'; from: string; to: string; notice: string | null; max_days: number; max_months: number }
  user_stats: {
    rows: { period: string; new_users: number; total_users: number; suspensions: number }[]
    totals: { new_users: number; suspensions: number; total_users: number }
  }
  transactions: { rows: DashboardTransactionRow[]; totals: DashboardTransactionRow }
  payments: {
    by_method: { payment_method: string; label: string; count: number }[]
    completed: number
    refund_under_review: number
    refunded: number
  }
  payout_status_labels: Record<'unpaid' | 'held' | 'refunded' | 'paid', string>
  /** Only for operators with the inquiry management permission */
  inquiries?: { open: number; in_progress: number }
  /** Only for operators who may view refund requests */
  refunds?: { awaiting_operator: number; awaiting_seller: number }
  reports: { open: number; in_progress: number }
}
