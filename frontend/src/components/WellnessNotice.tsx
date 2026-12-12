import { WELLNESS_NOTICE } from '../types/program'

/**
 * D7: the notice for diet / health programs, on the public detail, the checkout demo confirmation and the
 * purchased-program view (and the seller's preview, which shows what buyers will see).
 */
export function WellnessNotice({ text }: { text?: string | null }) {
  return (
    <div className="alert alert-info wellness-notice" role="note">
      <strong>ご注意</strong>
      <p>{text || WELLNESS_NOTICE}</p>
    </div>
  )
}

/** One meal note of a day (D3), shown under the day's exercises */
export function MealNote({ text }: { text?: string | null }) {
  if (!text) return null
  return (
    <div className="meal-note">
      <span className="meal-note-label">食事のメモ</span>
      <p className="pre-wrap">{text}</p>
    </div>
  )
}
