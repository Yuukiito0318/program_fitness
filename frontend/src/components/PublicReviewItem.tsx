import type { ReactNode } from 'react'
import { formatDateTime } from '../types/program'
import type { PublicReview } from '../types/review'
import { ReportButton } from './ReportButton'
import { StarDisplay } from './Stars'

/** One publicly shown review (public program detail and seller page). note: e.g. which program it is about. */
export function PublicReviewItem({ review: r, note }: { review: PublicReview; note?: ReactNode }) {
  return (
    <li className="review-item">
      <div className="review-item-head">
        <StarDisplay rating={r.rating} />
        {r.author_withdrawn ? <span className="muted">{r.nickname}</span> : <strong>{r.nickname ?? '名前未設定'}</strong>}
        <span className="muted">{formatDateTime(r.created_at)}</span>
        {r.edited && r.edited_at && <span className="muted">（編集済み：{formatDateTime(r.edited_at)}）</span>}
      </div>
      {note}
      <p className="review-item-body">{r.body}</p>
      <div className="report-links">
        <ReportButton target={{ target_kind: 'review', review_id: r.id }} label="このレビューを通報する" />
        {/* F6: a withdrawn author cannot be reported as a user (the review itself still can) */}
        {!r.author_withdrawn && (
          <ReportButton target={{ target_kind: 'user', context: 'review_author', review_id: r.id }} label="投稿者を通報する" />
        )}
      </div>
    </li>
  )
}
