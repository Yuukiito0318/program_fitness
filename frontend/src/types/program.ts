// Training program types (GET/POST/PATCH /api/my/programs).

export type ProgramCategory = 'power' | 'hypertrophy' | 'balance'
export type DurationUnit = 'week' | 'month'
export type ProgramStatus = 'draft' | 'published' | 'suspended' | 'admin_suspended'

export const STATUS_LABELS: Record<ProgramStatus, string> = {
  draft: '下書き',
  published: '販売中',
  suspended: '販売停止中',
  admin_suspended: '運営により停止中',
}

export const STATUS_BADGE: Record<ProgramStatus, string> = {
  draft: 'badge pending',
  published: 'badge ok',
  suspended: 'badge ng',
  admin_suspended: 'badge ng',
}

export const CATEGORY_LABELS: Record<ProgramCategory, string> = {
  power: 'パワー',
  hypertrophy: '筋肥大',
  balance: 'バランス',
}

// Spec: 期間は1週間から3ヶ月 (provisional: weeks 1-12 or months 1-3; same rule as the backend).
export const DURATION_UNITS: Record<DurationUnit, { label: string; min: number; max: number }> = {
  week: { label: '週', min: 1, max: 12 },
  month: { label: 'ヶ月', min: 1, max: 3 },
}

// Spec: 販売価格は100円から100,000円.
export const PRICE_MIN = 100
export const PRICE_MAX = 100_000

export type ProgramExercise = {
  name: string
  sets: number | null
  reps: string | null
  weight: string | null
  rest: string | null
  note: string | null
}

export type ProgramDay = {
  name: string
  note: string | null
  exercises: ProgramExercise[]
}

/** unverified / verified_demo (本人確認（デモ）済み) / not_available (outside development: no verification service yet) */
export type IdentityVerificationStatus = 'unverified' | 'verified_demo' | 'not_available'

export type SellerRequirements = {
  age: { required: number; met: boolean }
  training_years: { required: number; met: boolean }
  email_verified: { met: boolean }
  identity_verification: { status: IdentityVerificationStatus; verified_at: string | null; demo_available: boolean }
  /** 18+ and 3+ years (also the purchase condition) */
  self_declared_requirements_met: boolean
  /** All seller conditions: age, training years, email verified, identity verified (demo) */
  ready_to_sell: boolean
}

/** One sale start / resume condition (GET /api/my/programs/:id/sale). */
export type SaleCheck = {
  key: 'owner' | 'email_verified' | 'age' | 'training_years' | 'identity_verified' | 'missing_items' | 'valid' | 'agreed'
  label: string
  met: boolean
  message: string | null
  /** Where to fix it */
  fix: 'profile' | 'editor' | 'confirm' | null
}

export type SaleState = {
  status: ProgramStatus
  status_label: string
  buyers_count: number
  start_checks: SaleCheck[]
  can_start_sale: boolean
  resume_checks: SaleCheck[]
  can_resume: boolean
  /** reason is set only for operator actions (運営停止・解除) */
  history: { from: ProgramStatus; to: ProgramStatus; actor_type: 'seller' | 'dev_command' | 'admin'; reason: string | null; created_at: string }[]
}

export type ProgramSummary = {
  id: number
  status: ProgramStatus
  published_at: string | null
  title: string
  category: ProgramCategory | null
  duration_value: number | null
  duration_unit: DurationUnit | null
  split_method: string | null
  price: number | null
  days_count: number
  exercises_count: number
  updated_at: string
  status_label: string
  /** Demo orders of this program (any order counts, including refunded / revoked ones) */
  buyers_count: number
  can_edit: boolean
  can_start_sale: boolean
  can_suspend: boolean
  can_resume: boolean
  can_return_to_draft: boolean
  return_to_draft_blocked_reason: string | null
  /** Set while suspended by an operator (運営停止): the reason and time are shown to the seller */
  admin_suspension: { reason: string; suspended_at: string } | null
}

export type ProgramDetail = ProgramSummary & {
  description: string | null
  target_audience: string | null
  equipment: string | null
  days: ProgramDay[]
  missing_items: string[]
  creator: {
    nickname: string | null
    bio: string | null
    training_years: number
    seller_requirements: SellerRequirements
  }
  created_at: string
}

/** A published program in search results / favorites (GET /api/programs, /api/my/favorites). */
export type PublicProgramCard = {
  id: number
  title: string
  category: ProgramCategory | null
  duration_value: number | null
  duration_unit: DurationUnit | null
  split_method: string | null
  price: number | null
  days_count: number
  exercises_count: number
  published_at: string | null
  /** withdrawn: the seller withdrew — nickname is 「退会したユーザー」 and training_years is null (W5) */
  creator: { nickname: string | null; training_years: number | null; withdrawn?: boolean }
  favorited: boolean
  favorited_at?: string
}

/** Public detail before purchase: no per-exercise sets/reps/weight (only counts). */
export type PublicProgramDetail = Omit<PublicProgramCard, 'creator'> & {
  description: string | null
  target_audience: string | null
  equipment: string | null
  creator: { nickname: string | null; bio: string | null; training_years: number | null; withdrawn?: boolean; avatar_url?: string | null }
}

export type ProgramSearchResponse = {
  programs: PublicProgramCard[]
  total: number
  page: number
  per_page: number
  total_pages: number
}

export function formatDuration(value: number | null, unit: DurationUnit | null): string | null {
  if (!value || !unit) return null
  return unit === 'week' ? `${value}週間` : `${value}ヶ月`
}

export function formatPrice(price: number | null): string | null {
  return price == null ? null : `${price.toLocaleString('ja-JP')}円`
}

export function formatDateTime(iso: string): string {
  const d = new Date(iso)
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}/${pad(d.getMonth() + 1)}/${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}
