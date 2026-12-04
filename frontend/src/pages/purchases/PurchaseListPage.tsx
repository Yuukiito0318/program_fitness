import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatDateTime, formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE, remainingText, type Purchase } from '../../types/refund'
import { formatMonthDay } from '../../types/review'
import './refund.css'

// 購入履歴（購入日・金額・支払い方法・状況。返金申請の状況と申請期限）
export function PurchaseListPage() {
  const [purchases, setPurchases] = useState<Purchase[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ purchases: Purchase[] }>('/api/my/purchases')
      .then((d) => setPurchases(d.purchases))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <h1>購入履歴</h1>
      <p className="demo-note">
        デモです。購入はデモ注文で、実際の決済・返金は行われません。カード情報・口座情報は扱いません。
      </p>
      <Alert kind="error">{error}</Alert>
      {purchases === null && !error && <p className="muted">読み込み中…</p>}
      {purchases?.length === 0 && (
        <section className="card">
          <p>購入したプログラムはまだありません。</p>
          <p className="hint">
            プログラムの詳細ページの「購入手続きを体験する（デモ）」から、デモ注文として購入できます（開発環境のみ。実際の決済は行われません）。
          </p>
          <Link className="button secondary" to="/programs">
            プログラムを探す
          </Link>
        </section>
      )}
      <ul className="program-list">
        {purchases?.map((p) => (
          <li key={p.id} className="card purchase-card">
            <div className="purchase-head">
              <Link className="purchase-title" to={`/purchases/${p.id}`}>
                {p.title}
              </Link>
              <span className="badge ok">{p.payment_status_label}</span>
            </div>
            <dl className="details compact">
              <dt>注文番号</dt>
              <dd className="mono">{p.order_number}</dd>
              <dt>購入日時</dt>
              <dd>{formatDateTime(p.purchased_at)}</dd>
              <dt>金額</dt>
              <dd>{formatPrice(p.price) ?? '—'}</dd>
              <dt>支払い方法</dt>
              <dd>{p.payment_method_label}</dd>
              <dt>閲覧</dt>
              <dd>
                <span className={p.viewable ? 'badge ok' : 'badge ng'}>{p.viewable ? '閲覧できます' : '閲覧できません'}</span>
                {p.view_blocked_reason && <div className="hint">{p.view_blocked_reason}</div>}
              </dd>
              <dt>返金申請</dt>
              <dd>
                <RefundSummary purchase={p} />
              </dd>
              <dt>レビュー</dt>
              <dd>
                {p.review.posted ? (
                  <Link to={`/purchases/${p.id}#review`}>投稿済み（編集・削除）</Link>
                ) : p.review.can_post ? (
                  <Link to={`/purchases/${p.id}#review`}>レビューを書く</Link>
                ) : p.review.code === 'not_yet' ? (
                  <span className="muted">{formatMonthDay(p.review.available_on)}から投稿できます</span>
                ) : (
                  <span className="muted">{p.review.message}</span>
                )}
              </dd>
            </dl>
            <div className="button-row button-row-wrap">
              <Link className="button secondary small" to={`/purchases/${p.id}`}>
                {p.viewable ? 'プログラムを見る' : '詳細を見る'}
              </Link>
              {p.refund.request ? (
                <Link className="button secondary small" to={`/purchases/${p.id}/refund`}>
                  返金申請の状況
                </Link>
              ) : p.refund.can_request ? (
                <Link className="button small" to={`/purchases/${p.id}/refund`}>
                  返金を申請する
                </Link>
              ) : (
                <button type="button" className="button small" disabled>
                  {p.refund.window_open ? '返金申請できません' : '返金申請（期限切れ）'}
                </button>
              )}
            </div>
          </li>
        ))}
      </ul>
    </>
  )
}

function RefundSummary({ purchase: p }: { purchase: Purchase }) {
  const r = p.refund.request
  if (r) return <span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>
  if (p.refund.window_open) {
    return (
      <>
        期限 {formatDateTime(p.refund.deadline_at)}（{remainingText(p.refund.deadline_at)}）
      </>
    )
  }
  return (
    <>
      <span className="badge pending">期限切れ</span> {formatDateTime(p.refund.deadline_at)}まで
    </>
  )
}
