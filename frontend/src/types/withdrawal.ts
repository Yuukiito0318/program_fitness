/** GET /api/my/withdrawal — what happens on withdrawal and whether it can be done now (W3-W7). */
export type WithdrawalInfo = {
  can_withdraw: boolean
  /** Why it cannot be done now (W3: a refund request under review) */
  blockers: string[]
  /** Programs on sale that will be suspended (W4) */
  programs_to_suspend: { id: number; title: string }[]
  /** Programs suspended by an operator stay as they are */
  admin_suspended_programs_count: number
  training_logs_count: number
  /** Retention period of personal data and training logs after withdrawal (W7) */
  retention: { days: number; label: string }
}

/** POST /api/my/withdrawal */
export type WithdrawalResult = {
  message: string
  suspended_programs: string[]
  retention: { days: number; label: string }
}
