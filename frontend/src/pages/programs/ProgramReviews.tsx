import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { PublicReviewItem } from '../../components/PublicReviewItem'
import { StarDisplay } from '../../components/Stars'
import { api, ApiError } from '../../lib/api'
import type { PublicReviewList } from '../../types/review'

type Loaded = { key: string; data?: PublicReviewList; error?: string }

// 公開のレビュー一覧（表示中のものだけ）と星の平均・件数。投稿者はニックネームのみ。
export function ProgramReviews({ programId, seller }: { programId: number; seller?: { public_id: string; nickname: string | null } }) {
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
          {seller && (
            <p className="meta">
              販売者：<Link to={`/sellers/${seller.public_id}`}>{seller.nickname ?? '名前未設定'}</Link>
            </p>
          )}
          <p className="hint">購入から10日以上たった購入者が投稿したレビューです。</p>
          <ul className="review-list">
            {data.reviews.map((r) => (
              <PublicReviewItem key={r.id} review={r} />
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
