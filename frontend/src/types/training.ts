// Training log types (GET/POST/PATCH /api/my/training_logs, GET /api/my/training_programs).
// No payment information is ever part of these.

export type SnapshotExercise = {
  key: string
  name: string
  sets: number | null
  reps: string | null
  weight: string | null
  /** D3 planned time / distance (absent in older snapshots) */
  duration_minutes?: number | null
  distance_km?: number | null
}

/** A program the user can record for. Content is the snapshot at access time (not the live program). */
export type TrainingProgram = {
  access_id: number
  title: string
  /** D1 (older orders = training) */
  genre?: import('./program').ProgramGenre
  genre_label?: string
  recordable: boolean
  /** "dev_demo" = a demo order (development / test only), not a real purchase. Real purchases are not implemented. */
  access_kind: 'dev_demo'
  granted_at: string
  days?: { name: string; meal_note?: string | null; exercises: SnapshotExercise[] }[]
}

export type TrainingSet = { weight: number; reps: number }

export type TrainingLog = {
  id: number
  trained_on: string
  note: string | null
  /** D4 その日の食事のメモ（体重は記録しない） */
  meal_note: string | null
  program: TrainingProgram
  /** D4: duration_minutes / distance_km actually done (null when not recorded) */
  exercises: { key: string; name: string; sets: TrainingSet[]; duration_minutes: number | null; distance_km: number | null }[]
  created_at: string
  updated_at: string
}

export type TrainingLogListResponse = {
  logs: TrainingLog[]
  total: number
  page: number
  per_page: number
  total_pages: number
  filter_options: { programs: TrainingProgram[]; exercises: string[] }
}

// Same technical limits as the backend (provisional).
export const NOTE_MAX_LENGTH = 200
export const MEAL_NOTE_MAX_LENGTH = 1000
export const DURATION_MAX = 600
export const DISTANCE_MAX = 100
export const MAX_SETS = 20
export const MAX_EXERCISES = 30
export const WEIGHT_MAX = 1000
export const REPS_MAX = 999

export function formatWeight(w: number): string {
  return w === 0 ? '自重' : `${w}kg`
}

export function formatTrainedOn(iso: string): string {
  const [y, m, d] = iso.split('-').map(Number)
  const day = ['日', '月', '火', '水', '木', '金', '土'][new Date(y, m - 1, d).getDay()]
  return `${y}/${m}/${d}（${day}）`
}

export function planText(ex: SnapshotExercise): string {
  const parts = [ex.sets ? `${ex.sets}セット` : null, ex.reps ? `${ex.reps}回` : null, ex.weight].filter(Boolean)
  const extra = [ex.duration_minutes != null ? `${ex.duration_minutes}分` : null, ex.distance_km != null ? `${Number(ex.distance_km)}km` : null].filter(Boolean)
  const text = [parts.join(' × '), ...extra].filter(Boolean).join(' ・ ')
  return text ? `予定: ${text}` : ''
}

/** A planned exercise with only time / distance (e.g. walking): recording starts without a set row */
export const isTimeOnlyPlan = (ex: SnapshotExercise) =>
  !ex.sets && !ex.reps && !ex.weight && (ex.duration_minutes != null || ex.distance_km != null)

/** 「35分 ・ 3.2km」 for a recorded exercise */
export function formatRecordedTimeDistance(ex: { duration_minutes: number | null; distance_km: number | null }): string {
  return [ex.duration_minutes != null ? `${ex.duration_minutes}分` : null, ex.distance_km != null ? `${Number(ex.distance_km)}km` : null]
    .filter(Boolean)
    .join(' ・ ')
}
