import { useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { DemoNotice } from '../../demo/checkout/DemoNotice'
import { useLatestQuery } from '../../lib/useLatestQuery'
import { yen } from '../../types/sales'
import type { AdminDashboard, DashboardTransactionRow } from '../types'

const PAYOUT_KEYS = ['unpaid', 'held', 'refunded', 'paid'] as const

// ダッシュボード（4-2）：今の状態と対応待ちの件数、期間の集計（ユーザー・取引・決済）。日別・月別は日本時間で区切る。
// グラフは作らず表で表示する。取引・決済はデモ注文の集計（実際の決済はない）。
export function AdminDashboardPage() {
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const { result, loading } = useLatestQuery<AdminDashboard>(`/api/admin/dashboard${key ? `?${key}` : ''}`)
  const data = result?.data
  const unit = params.get('unit') === 'month' ? 'month' : 'day'
  const [form, setForm] = useState({ from: params.get('from') ?? '', to: params.get('to') ?? '' })

  const apply = (next: { unit: string; from: string; to: string }) => {
    const p = new URLSearchParams()
    if (next.unit === 'month') p.set('unit', 'month')
    if (next.from) p.set('from', next.from)
    if (next.to) p.set('to', next.to)
    setParams(p)
  }
  const changeUnit = (value: string) => {
    setForm({ from: '', to: '' }) // the date format differs between day and month
    apply({ unit: value, from: '', to: '' })
  }
  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    apply({ unit, ...form })
  }

  const periodHead = unit === 'day' ? '日付' : '月'
  return (
    <>
      <h1>ダッシュボード</h1>
      <Alert kind="error">{result?.error}</Alert>
      <div className="stat-grid">
        <Stat label="ユーザー総数" value={data?.users.total} to="/admin/users" />
        <Stat label="停止中ユーザー" value={data?.users.suspended} to="/admin/users?status=suspended" warn />
        <Stat label="新規登録（直近7日）" value={data?.users.new_last_7_days} />
        {data?.inquiries && (
          <>
            <Stat label="未対応の問い合わせ" value={data.inquiries.open} to="/admin/inquiries?status=open" warn />
            <Stat label="対応中の問い合わせ" value={data.inquiries.in_progress} to="/admin/inquiries?status=in_progress" />
          </>
        )}
        {data?.reports && (
          <>
            <Stat label="未対応の通報" value={data.reports.open} to="/admin/reports?status=open" warn />
            <Stat label="対応中の通報" value={data.reports.in_progress} to="/admin/reports?status=in_progress" />
          </>
        )}
        {data?.refunds && (
          <>
            <Stat label="審査待ちの返金（運営審査中）" value={data.refunds.awaiting_operator} to="/admin/refunds?status=operator_reviewing" warn />
            <Stat label="販売者確認中の返金" value={data.refunds.awaiting_seller} to="/admin/refunds?status=seller_reviewing" />
          </>
        )}
      </div>

      <h2 className="dashboard-heading">期間の集計</h2>
      <form className="card form admin-filters dashboard-filters" onSubmit={handleSubmit} noValidate>
        <SelectField label="集計の単位" name="unit" value={unit} onChange={(e) => changeUnit(e.target.value)}
          options={[{ value: 'day', label: '日別' }, { value: 'month', label: '月別' }]} />
        <Field label={unit === 'day' ? '開始日' : '開始月'} name="from" type={unit === 'day' ? 'date' : 'month'} value={form.from}
          onChange={(e) => setForm({ ...form, from: e.target.value })} />
        <Field label={unit === 'day' ? '終了日' : '終了月'} name="to" type={unit === 'day' ? 'date' : 'month'} value={form.to}
          onChange={(e) => setForm({ ...form, to: e.target.value })} />
        <div className="admin-filter-actions">
          <button type="submit" className="button">
            表示
          </button>
        </div>
      </form>
      {data && (
        <p className="hint">
          {data.period.from}〜{data.period.to}（日本時間。{unit === 'day' ? `日別は最大${data.period.max_days}日` : `月別は最大${data.period.max_months}か月`}。
          空欄のときは直近{unit === 'day' ? '14日' : '6か月'}）{loading && ' 読み込み中…'}
        </p>
      )}
      {data?.period.notice && <Alert kind="info">{data.period.notice}</Alert>}

      {data && (
        <>
          <section className="dashboard-section" id="dashboard-users">
            <h3>ユーザー</h3>
            <div className="stats-scroll">
              <table className="stats-table">
                <thead>
                  <tr>
                    <th>{periodHead}</th>
                    <th>新規登録数</th>
                    <th>総登録数（期間の終わり）</th>
                    <th>停止数（停止した件数）</th>
                  </tr>
                </thead>
                <tbody>
                  {data.user_stats.rows.map((r) => (
                    <tr key={r.period}>
                      <th scope="row">{r.period}</th>
                      <td>{r.new_users}</td>
                      <td>{r.total_users}</td>
                      <td>{r.suspensions}</td>
                    </tr>
                  ))}
                </tbody>
                <tfoot>
                  <tr>
                    <th scope="row">合計</th>
                    <td>{data.user_stats.totals.new_users}</td>
                    <td>{data.user_stats.totals.total_users}</td>
                    <td>{data.user_stats.totals.suspensions}</td>
                  </tr>
                </tfoot>
              </table>
            </div>
            <p className="hint">総登録数は退会したユーザーも含みます。停止数は、その期間にアカウント停止を始めた件数です。</p>
          </section>

          <section className="dashboard-section" id="dashboard-transactions">
            <h3>取引（デモ注文）</h3>
            <DemoNotice title="デモ注文の集計です。実際の決済・支払いは行われていません" />
            <div className="stats-scroll">
              <table className="stats-table">
                <thead>
                  <tr>
                    <th>{periodHead}</th>
                    <th>販売数（購入数）</th>
                    <th>売上（販売価格の合計）</th>
                    <th>運営手数料（8%）</th>
                    {PAYOUT_KEYS.map((k) => (
                      <th key={k}>{data.payout_status_labels[k]}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {data.transactions.rows.map((r) => (
                    <TransactionRow key={r.period} row={r} />
                  ))}
                </tbody>
                <tfoot>
                  <TransactionRow row={data.transactions.totals} />
                </tfoot>
              </table>
            </div>
            <p className="hint">
              売上と運営手数料は、返金完了の注文を除いた額です（販売数には含みます）。支払いの状態の件数は「
              <Link to="/admin/sales">決済・売上・支払い</Link>」と同じ区分です。
            </p>
          </section>

          <section className="dashboard-section" id="dashboard-payments">
            <h3>決済（デモ注文）</h3>
            <div className="stats-scroll">
              <table className="stats-table">
                <thead>
                  <tr>
                    {data.payments.by_method.map((m) => (
                      <th key={m.payment_method}>{m.label}</th>
                    ))}
                    <th>支払い済み（デモ）</th>
                    <th>返金申請中</th>
                    <th>返金済み</th>
                  </tr>
                </thead>
                <tbody>
                  <tr>
                    {data.payments.by_method.map((m) => (
                      <td key={m.payment_method}>{m.count}</td>
                    ))}
                    <td>{data.payments.completed}</td>
                    <td>{data.payments.refund_under_review}</td>
                    <td>{data.payments.refunded}</td>
                  </tr>
                </tbody>
              </table>
            </div>
            <p className="hint">
              期間内に購入されたデモ注文の件数です。実際の決済がないため、「未払い」「失敗」は対象外です（デモ注文はすべて支払いが完了した扱いです。コンビニ決済の支払い待ちは注文になりません）。
            </p>
          </section>
        </>
      )}
    </>
  )
}

function TransactionRow({ row }: { row: DashboardTransactionRow }) {
  return (
    <tr>
      <th scope="row">{row.period}</th>
      <td>{row.orders}</td>
      <td>{yen(row.sales)}</td>
      <td>{yen(row.platform_fee)}</td>
      {PAYOUT_KEYS.map((k) => (
        <td key={k}>{row.payout[k]}</td>
      ))}
    </tr>
  )
}

function Stat({ label, value, to, warn }: { label: string; value?: number; to?: string; warn?: boolean }) {
  const body = (
    <>
      <span className="stat-label">{label}</span>
      <span className={warn && value ? 'stat-value warn' : 'stat-value'}>{value?.toLocaleString() ?? '—'}</span>
    </>
  )
  return to ? (
    <Link className="card stat" to={to}>
      {body}
    </Link>
  ) : (
    <div className="card stat">{body}</div>
  )
}
