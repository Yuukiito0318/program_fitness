// Training program types (GET/POST/PATCH /api/my/programs).

/** ダイエット・健康系（2026-12-12 の決定 D1）: ジャンル。既存のプログラムはすべて筋トレ */
export type ProgramGenre = 'training' | 'diet' | 'health'
export type ProgramCategory =
  | 'power' | 'hypertrophy' | 'balance'
  | 'cardio' | 'diet_training' | 'diet_and_exercise'
  | 'stretch' | 'yoga' | 'posture' | 'fitness'
export type DurationUnit = 'week' | 'month'
export type ProgramStatus = 'draft' | 'published' | 'suspended' | 'admin_hidden' | 'admin_suspended' | 'admin_ended'

/** 4-4: the operator's 非公開・販売停止・公開終了 (the seller cannot do anything during them) */
export const ADMIN_LOCKED_STATUSES: ProgramStatus[] = ['admin_hidden', 'admin_suspended', 'admin_ended']

export const STATUS_LABELS: Record<ProgramStatus, string> = {
  draft: '下書き',
  published: '販売中',
  suspended: '販売停止中',
  admin_hidden: '運営により非公開',
  admin_suspended: '運営により販売停止',
  admin_ended: '運営により公開終了',
}

export const STATUS_BADGE: Record<ProgramStatus, string> = {
  draft: 'badge pending',
  published: 'badge ok',
  suspended: 'badge ng',
  admin_hidden: 'badge ng',
  admin_suspended: 'badge ng',
  admin_ended: 'badge ng',
}

export const GENRE_LABELS: Record<ProgramGenre, string> = {
  training: '筋トレ',
  diet: 'ダイエット',
  health: '健康',
}

/** D2: ジャンルの中の区分（筋トレの3つは今のまま）。サーバー（Program::CATEGORIES_BY_GENRE）と同じ */
export const CATEGORIES_BY_GENRE: Record<ProgramGenre, Partial<Record<ProgramCategory, string>>> = {
  training: { power: 'パワー', hypertrophy: '筋肥大', balance: 'バランス' },
  diet: { cardio: '有酸素運動', diet_training: '筋トレ併用', diet_and_exercise: '食事と運動' },
  health: { stretch: 'ストレッチ', yoga: 'ヨガ', posture: '姿勢改善', fitness: '体力づくり' },
}

export const CATEGORY_LABELS = Object.assign({}, ...Object.values(CATEGORIES_BY_GENRE)) as Record<ProgramCategory, string>

export const genreOptions = () => Object.entries(GENRE_LABELS).map(([value, label]) => ({ value, label }))
export const categoryOptions = (genre: ProgramGenre | '' | null | undefined) =>
  Object.entries(genre ? CATEGORIES_BY_GENRE[genre] : CATEGORY_LABELS).map(([value, label]) => ({ value, label: label as string }))

/** D6 / D7 / D8 apply to these genres */
export const isWellnessGenre = (genre: ProgramGenre | null | undefined) => genre === 'diet' || genre === 'health'
/** D7: shown for diet / health programs (the same text as Program::WELLNESS_NOTICE) */
export const WELLNESS_NOTICE = '医療行為ではありません。持病や体調に不安がある人は、医師に相談してから始めてください。'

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
  /** D3: 時間（分）・距離（km）。古い購入時点の内容にはない */
  duration_minutes?: number | null
  distance_km?: number | null
}

export type ProgramDay = {
  name: string
  note: string | null
  /** D3: 日ごとの食事のメモ。古い購入時点の内容にはない */
  meal_note?: string | null
  exercises: ProgramExercise[]
}

/** One line for an exercise: 「3セット × 10回 ・ 80kg ・ 休憩 2分 ・ 30分 ・ 2.5km」 ('—' when nothing is set) */
export function exerciseSpec(ex: Pick<ProgramExercise, 'sets' | 'reps' | 'weight' | 'rest' | 'duration_minutes' | 'distance_km'>): string {
  const parts: string[] = []
  if (ex.sets != null && ex.reps) parts.push(`${ex.sets}セット × ${ex.reps}回`)
  else if (ex.sets != null) parts.push(`${ex.sets}セット`)
  else if (ex.reps) parts.push(`${ex.reps}回`)
  if (ex.weight) parts.push(ex.weight)
  if (ex.rest) parts.push(`休憩 ${ex.rest}`)
  parts.push(...formatTimeDistance(ex))
  return parts.join(' ・ ') || '—'
}

/** 「30分」「2.5km」 for an exercise (empty parts are left out) */
export function formatTimeDistance(ex: { duration_minutes?: number | null; distance_km?: number | null }): string[] {
  const parts: string[] = []
  if (ex.duration_minutes != null) parts.push(`${ex.duration_minutes}分`)
  if (ex.distance_km != null) parts.push(`${Number(ex.distance_km)}km`)
  return parts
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
  key: 'owner' | 'email_verified' | 'age' | 'training_years' | 'identity_verified' | 'missing_items' | 'valid' | 'agreed' | 'agreed_no_claims'
  label: string
  met: boolean
  message: string | null
  /** Where to fix it */
  fix: 'profile' | 'editor' | 'confirm' | null
}

export type SaleState = {
  status: ProgramStatus
  status_label: string
  genre: ProgramGenre
  genre_label: string
  /** D8: the extra agreement for diet / health (null for 筋トレ) */
  no_claims_agreement: string | null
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
  genre: ProgramGenre
  genre_label: string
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
  /** Set during the operator's 非公開・販売停止・公開終了 (4-4): the reason and time are shown to the seller */
  admin_suspension: {
    reason: string
    suspended_at: string
    /** 4-4: hide 非公開 / stop 販売停止 / end 公開終了 */
    kind: 'hide' | 'stop' | 'end'
    label: string
    buyers_can_view: boolean
    releasable: boolean
  } | null
}

export type ProgramDetail = ProgramSummary & {
  description: string | null
  target_audience: string | null
  equipment: string | null
  /** D7 (null for 筋トレ) */
  wellness_notice: string | null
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
  genre: ProgramGenre
  genre_label: string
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
  /** Only in the recommended programs (home) */
  review_summary?: { count: number; average: number }
}

/** Public detail before purchase: no per-exercise sets/reps/weight (only counts). */
export type PublicProgramDetail = Omit<PublicProgramCard, 'creator'> & {
  description: string | null
  target_audience: string | null
  equipment: string | null
  /** D7 (null for 筋トレ) */
  wellness_notice: string | null
  /** D6: 「18歳以上」 (diet / health) or 「18歳以上・トレーニング歴3年以上」 (筋トレ) */
  purchase_requirements_label: string
  creator: { nickname: string | null; bio: string | null; training_years: number | null; withdrawn?: boolean; avatar_url?: string | null; /** Seller page (/sellers/:public_id); null when it is not shown */ public_id: string | null }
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
