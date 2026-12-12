import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { DemoNotice } from '../../demo/checkout/DemoNotice'
import { api, ApiError } from '../../lib/api'
import { formatDateTime } from '../../types/program'
import {
  formatDay,
  PAYMENT_FEE_NOTE,
  PAYOUT_DEMO_TITLE,
  PAYOUT_STATUS_BADGE,
  yen,
  type SalesOrderList,
  type SalesOverview,
} from '../../types/sales'
import '../purchases/refund.css'
import './sales.css'

// 販売者：売上（デモ）。商品別の販売数・売上分、保留中の額、受取予定額、支払履歴、注文ごとの明細。購入者の情報は出さない。
export function SalesPage() {
  const [data, setData] = useState<SalesOverview | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<SalesOverview>('/api/my/sales')
      .then(setData)
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <h1>売上</h1>
      <DemoNotice title={PAYOUT_DEMO_TITLE} detail={PAYMENT_FEE_NOTE} />
      <Alert kind="error">{error}</Alert>
      {!data && !error && <p className="muted">読み込み中…</p>}
      {data && (
        <>
          <dl className="sales-summary">
            <div className="card">
              <dt>受取予定額（次の支払いの対象）</dt>
              <dd>{yen(data.summary.next_payment_amount)}</dd>
              <p className="hint">支払い予定日：{formatDay(data.summary.next_payment_date)} 以降</p>
            </div>
            <div className="card">
              <dt>その後の受取予定額</dt>
              <dd>{yen(data.summary.later_amount)}</dd>
              <p className="hint">次の支払いより後の週の分</p>
            </div>
            <div className="card">
              <dt>保留中の額</dt>
              <dd>{yen(data.summary.held)}</dd>
              <p className="hint">返金の審査が終わるまで支払われません</p>
            </div>
            <div className="card">
              <dt>売上分の合計</dt>
              <dd>{yen(data.summary.seller_share_total)}</dd>
              <p className="hint">これまでの合計（保留中・支払済みを含む。返金完了は0円）</p>
            </div>
          </dl>
          <p className="hint sales-note">決済手数料：未確定 ・ 支払いの区切り（仮）：{data.schedule}</p>

          <section className="card" id="sales-products">
            <h2>商品別の売上</h2>
            {data.products.length === 0 && <p className="muted">まだ売上はありません。</p>}
            <ul className="sales-list">
              {data.products.map((p) => (
                <li key={p.program_id ?? p.title}>
                  <div className="purchase-head">
                    {p.program_id ? (
                      <Link className="purchase-title" to={`/my/programs/${p.program_id}`}>
                        {p.title}
                      </Link>
                    ) : (
                      <span className="purchase-title">{p.title}</span>
                    )}
                    <strong className="sales-amount">{yen(p.seller_share)}</strong>
                  </div>
                  <p className="meta">
                    販売数 {p.sold_count}件{p.refunded_count > 0 && `（うち返金完了 ${p.refunded_count}件）`} ・ {p.status_label}
                  </p>
                </li>
              ))}
            </ul>
          </section>

          <section className="card" id="sales-upcoming">
            <h2>受取予定</h2>
            {data.upcoming.length === 0 && <p className="muted">受取予定の売上はありません。</p>}
            <ul className="sales-list">
              {data.upcoming.map((u) => (
                <li key={u.week_start}>
                  <div className="purchase-head">
                    <span>
                      {formatDay(u.week_start)}〜{formatDay(u.week_end)} の販売分（{u.orders_count}件）
                    </span>
                    <strong className="sales-amount">{yen(u.amount)}</strong>
                  </div>
                  <p className="meta">支払い予定日：{formatDay(u.payment_date)} 以降</p>
                </li>
              ))}
            </ul>
          </section>

          <section className="card" id="sales-payouts">
            <h2>支払履歴</h2>
            {data.payouts.length === 0 && <p className="muted">支払いの記録はまだありません。</p>}
            <ul className="sales-list">
              {data.payouts.map((p) => (
                <li key={p.id}>
                  <div className="purchase-head">
                    <span>
                      {formatDay(p.week_start)}〜{formatDay(p.week_end)} の販売分（{p.orders_count}件）
                    </span>
                    <strong className="sales-amount">{yen(p.amount)}</strong>
                  </div>
                  <p className="meta">
                    <span className={PAYOUT_STATUS_BADGE.paid}>支払済み（デモ）</span> {formatDateTime(p.paid_at)}
                  </p>
                </li>
              ))}
            </ul>
          </section>

          <SalesOrders />
        </>
      )}
      <p className="meta">
        <Link to="/my/programs">マイプログラム</Link> ・ <Link to="/sales/refunds">販売したプログラムの返金申請</Link>
      </p>
    </>
  )
}

function SalesOrders() {
  const [page, setPage] = useState(1)
  const [data, setData] = useState<SalesOrderList | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    let stale = false // a newer request has started: ignore this answer, even if it arrives later
    api
      .get<SalesOrderList>(`/api/my/sales/orders${page > 1 ? `?page=${page}` : ''}`)
      .then((d) => !stale && setData(d))
      .catch((e: unknown) => !stale && setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
    return () => {
      stale = true
    }
  }, [page])

  return (
    <section className="card" id="sales-orders">
      <h2>注文ごとの明細</h2>
      <Alert kind="error">{error}</Alert>
      {!data && !error && <p className="muted">読み込み中…</p>}
      {data?.total === 0 && <p className="muted">まだ注文はありません。</p>}
      <ul className="sales-list">
        {data?.orders.map((o) => (
          <li key={o.order_number}>
            <div className="purchase-head">
              <span className="purchase-title">{o.program_title}</span>
              <span className={PAYOUT_STATUS_BADGE[o.payout_status]}>{o.payout_status_label}</span>
            </div>
            <dl className="details compact">
              <dt>注文番号</dt>
              <dd className="mono">{o.order_number}</dd>
              <dt>購入完了日時</dt>
              <dd>{formatDateTime(o.purchased_at)}</dd>
              <dt>販売価格</dt>
              <dd>{yen(o.price)}</dd>
              <dt>運営手数料</dt>
              <dd>{yen(o.platform_fee)}</dd>
              <dt>決済手数料</dt>
              <dd>未確定</dd>
              <dt>売上分</dt>
              <dd>
                <strong>{yen(o.seller_share)}</strong>
              </dd>
              {o.paid_at && (
                <>
                  <dt>支払い日時</dt>
                  <dd>{formatDateTime(o.paid_at)}</dd>
                </>
              )}
            </dl>
          </li>
        ))}
      </ul>
      {data && data.total_pages > 1 && (
        <nav className="pagination" aria-label="明細のページ">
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
