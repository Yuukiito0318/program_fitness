import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'
import { Avatar } from '../../components/Avatar'
import { Alert } from '../../components/Form'
import { PublicProgramCard } from '../../components/PublicProgramCard'
import { PublicReviewItem } from '../../components/PublicReviewItem'
import { ReportButton } from '../../components/ReportButton'
import { StarDisplay } from '../../components/Stars'
import { api, ApiError } from '../../lib/api'
import type { SellerPageResponse, SellerReviewList } from '../../types/seller'

type State = { id: string; data?: SellerPageResponse; error?: string }

// 販売者ページ（公開。URL は users.public_id）。販売実績は販売中の商品数とレビューの星の平均・件数だけ（購入数・売上は出さない）。
// Shown only while the seller has something on sale; otherwise the API answers 404.
export function SellerPage() {
  const { publicId = '' } = useParams()
  const [state, setState] = useState<State | null>(null)

  useEffect(() => {
    api
      .get<SellerPageResponse>(`/api/sellers/${encodeURIComponent(publicId)}`)
      .then((data) => setState({ id: publicId, data }))
      .catch((e: unknown) => setState({ id: publicId, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [publicId])

  if (state?.id !== publicId) return <p className="muted">読み込み中…</p>
  if (!state.data) {
    return (
      <>
        <Alert kind="error">{state.error}</Alert>
        <Link to="/programs">プログラムを探す</Link>
      </>
    )
  }

  const { seller, stats, programs } = state.data
  const { average, count } = stats.reviews

  return (
    <>
      <p className="meta">
        <Link to="/programs">← プログラムを探す</Link>
      </p>

      <section className="card">
        <div className="avatar-row">
          <Avatar url={seller.avatar_url} name={seller.nickname} size={72} />
          <h1 className="seller-name">{seller.nickname ?? '名前未設定'}</h1>
        </div>
        <dl className="details">
          <dt>トレーニング歴</dt>
          <dd>{seller.training_years}年</dd>
          <dt>自己紹介</dt>
          <dd className="pre-wrap">{seller.bio || <span className="muted">未設定</span>}</dd>
        </dl>
        <h2>販売実績</h2>
        <dl className="details">
          <dt>販売中の商品</dt>
          <dd>{stats.programs_count}件</dd>
          <dt>レビュー</dt>
          <dd>
            {count > 0 && average !== null ? (
              <span className="rating-line">
                <StarDisplay rating={average} /> {average.toFixed(1)}（{count}件）
              </span>
            ) : (
              <span className="muted">まだレビューはありません。</span>
            )}
          </dd>
        </dl>
        {/* The server finds the seller from one of their programs on sale (no user id is sent: R5) */}
        {programs[0] && (
          <ReportButton target={{ target_kind: 'user', context: 'program_seller', program_id: programs[0].id }} label="この販売者を通報する" />
        )}
      </section>

      <h2>販売中の商品</h2>
      <ul className="program-list">
        {programs.map((p) => (
          <PublicProgramCard key={p.id} program={p} />
        ))}
      </ul>

      <SellerReviews key={publicId} publicId={publicId} />
    </>
  )
}

function SellerReviews({ publicId }: { publicId: string }) {
  const [page, setPage] = useState(1)
  const [loaded, setLoaded] = useState<{ page: number; data?: SellerReviewList; error?: string } | null>(null)

  useEffect(() => {
    api
      .get<SellerReviewList>(`/api/sellers/${encodeURIComponent(publicId)}/reviews${page > 1 ? `?page=${page}` : ''}`)
      .then((data) => setLoaded({ page, data }))
      .catch((e: unknown) => setLoaded({ page, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [publicId, page])

  const data = loaded?.data
  return (
    <section className="card" id="reviews">
      <h2>レビュー</h2>
      <Alert kind="error">{loaded?.error}</Alert>
      {!loaded && <p className="muted">読み込み中…</p>}
      {data?.total === 0 && <p className="muted">まだレビューはありません。</p>}
      {data && (
        <ul className="review-list">
          {data.reviews.map((r) => (
            <PublicReviewItem
              key={r.id}
              review={r}
              note={
                <p className="meta">
                  商品：<Link to={`/programs/${r.program.id}`}>{r.program.title}</Link>
                </p>
              }
            />
          ))}
        </ul>
      )}
      {data && data.total_pages > 1 && (
        <nav className="pagination" aria-label="レビューのページ">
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
    </section>
  )
}
