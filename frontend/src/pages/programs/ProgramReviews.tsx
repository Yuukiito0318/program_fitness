import { useEffect, useState } from 'react'
import { Alert } from '../../components/Form'
import { ReportButton } from '../../components/ReportButton'
import { StarDisplay } from '../../components/Stars'
import { api, ApiError } from '../../lib/api'
import { formatDateTime } from '../../types/program'
import type { PublicReviewList } from '../../types/review'

type Loaded = { key: string; data?: PublicReviewList; error?: string }

// 公開のレビュー一覧（表示中のものだけ）と星の平均・件数。投稿者はニックネームのみ。
export function ProgramReviews({ programId }: { programId: number }) {
  const [page, setPage] = useState(1)
  const key = `${programId}:${page}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)

  useEffect(() => {
    api
      .get<PublicReviewList>(`/api/programs/${programId}/reviews${page > 1 ? `?page=${page}` : ''}`)
      .then((data) => setLoaded({ key, data }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [programId, page, key])

  const data = loaded?.data

  return (
    <section className="card" id="reviews">
      <h2>レビュー</h2>
      <Alert kind="error">{loaded?.error}</Alert>
      {!loaded && <p className="muted">読み込み中…</p>}
      {data && (
        <>
          <div className="review-summary">
            {data.summary.count > 0 && data.summary.average !== null ? (
              <>
                <StarDisplay rating={data.summary.average} size="large" />
                <span className="review-average">{data.summary.average.toFixed(1)}</span>
                <span className="muted">（{data.summary.count}件）</span>
              </>
            ) : (
              <span className="muted">まだレビューはありません。</span>
            )}
          </div>
          <p className="hint">購入から10日以上たった購入者が投稿したレビューです。</p>
          <ul className="review-list">
            {data.reviews.map((r) => (
              <li key={r.id} className="review-item">
                <div className="review-item-head">
                  <StarDisplay rating={r.rating} />
                  {r.author_withdrawn ? (
                    <span className="muted">{r.nickname}</span>
                  ) : (
                    <strong>{r.nickname ?? '名前未設定'}</strong>
                  )}
                  <span className="muted">{formatDateTime(r.created_at)}</span>
                  {r.edited && r.edited_at && <span className="muted">（編集済み：{formatDateTime(r.edited_at)}）</span>}
                </div>
                <p className="review-item-body">{r.body}</p>
                <div className="report-links">
                  <ReportButton target={{ target_kind: 'review', review_id: r.id }} label="このレビューを通報する" />
                  {/* F6: a withdrawn author cannot be reported as a user (the review itself still can) */}
                  {!r.author_withdrawn && (
                    <ReportButton target={{ target_kind: 'user', context: 'review_author', review_id: r.id }} label="投稿者を通報する" />
                  )}
                </div>
              </li>
            ))}
          </ul>
          {data.total_pages > 1 && (
            <nav className="pagination">
              <button type="button" className="button secondary small" disabled={page <= 1} onClick={() => setPage(page - 1)}>
                ← 前へ
              </button>
              <span>
                {data.page} / {data.total_pages}
              </span>
              <button type="button" className="button secondary small" disabled={page >= data.total_pages} onClick={() => setPage(page + 1)}>
                次へ →
              </button>
            </nav>
          )}
        </>
      )}
    </section>
  )
}
