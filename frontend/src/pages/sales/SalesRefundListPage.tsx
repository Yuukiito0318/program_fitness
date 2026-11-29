import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatDateTime, formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE, remainingText, type SellerRefundRequest } from '../../types/refund'
import '../purchases/refund.css'

// 販売者：自分が販売したプログラムの返金申請一覧（購入者の個人情報は表示しない）
export function SalesRefundListPage() {
  const [requests, setRequests] = useState<SellerRefundRequest[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ refund_requests: SellerRefundRequest[] }>('/api/my/sales_refund_requests')
      .then((d) => setRequests(d.refund_requests))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <h1>返金申請（販売したプログラム）</h1>
      <p className="demo-note">デモです。実際の返金・売上の変動は発生しません。購入者のお名前・連絡先・カード情報・口座情報は表示されません。</p>
      <Alert kind="error">{error}</Alert>
      {requests === null && !error && <p className="muted">読み込み中…</p>}
      {requests?.length === 0 && (
        <section className="card">
          <p>返金申請はありません。</p>
        </section>
      )}
      <ul className="program-list">
        {requests?.map((r) => (
          <li key={r.id} className="card purchase-card">
            <div className="purchase-head">
              <Link className="purchase-title" to={`/sales/refunds/${r.id}`}>
                {r.program_title}
              </Link>
              <span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>
            </div>
            <dl className="details compact">
              <dt>注文番号</dt>
              <dd className="mono">{r.order_number}</dd>
              <dt>金額</dt>
              <dd>{formatPrice(r.price) ?? '—'}</dd>
              <dt>申請日時</dt>
              <dd>{formatDateTime(r.requested_at)}</dd>
              <dt>対応期限</dt>
              <dd>
                {formatDateTime(r.seller_deadline_at)}{' '}
                {r.responded ? (
                  <span className="badge ok">送信済み</span>
                ) : r.can_respond ? (
                  <strong>{remainingText(r.seller_deadline_at)}</strong>
                ) : r.decision ? null : (
                  <span className="badge pending">期限切れ・運営が直接審査</span>
                )}
              </dd>
            </dl>
            <Link className={r.can_respond ? 'button small' : 'button secondary small'} to={`/sales/refunds/${r.id}`}>
              {r.can_respond ? '内容を確認して意見を送る' : '詳細を見る'}
            </Link>
          </li>
        ))}
      </ul>
    </>
  )
}
