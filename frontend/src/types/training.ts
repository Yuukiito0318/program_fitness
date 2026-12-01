// Training log types (GET/POST/PATCH /api/my/training_logs, GET /api/my/training_programs).
// No payment information is ever part of these.

export type SnapshotExercise = {
  key: string
  name: string
  sets: number | null
  reps: string | null
  weight: string | null
}

/** A program the user can record for. Content is the snapshot at access time (not the live program). */
export type TrainingProgram = {
  access_id: number
  title: string
  recordable: boolean
  /** "dev_demo" = a demo order (development / test only), not a real purchase. Real purchases are not implemented. */
  access_kind: 'dev_demo'
  granted_at: string
  days?: { name: string; exercises: SnapshotExercise[] }[]
}

export type TrainingSet = { weight: number; reps: number }

export type TrainingLog = {
  id: number
  trained_on: string
  note: string | null
  program: TrainingProgram
  exercises: { key: string; name: string; sets: TrainingSet[] }[]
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
  return parts.length ? `予定: ${parts.join(' × ')}` : ''
}
