import { useEffect, useState } from 'react'
import { Alert } from '../../components/Form'
import { useConfirm } from '../../components/confirm'
import { api, ApiError } from '../../lib/api'
import { formatDay, yen } from '../../types/sales'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { SalesTabs } from '../components/SalesTabs'
import { formatDateTime } from '../format'
import type { AdminPayoutsResponse, AdminPayoutTarget, AdminSalesUserRef } from '../types'

const userLabel = (u: AdminSalesUserRef) => (
  <>
    {u.nickname ?? '（未設定）'} #{u.id}
    {u.email_address && <div className="muted">{u.email_address}</div>}
  </>
)

// 決済・売上・支払い：週ごと・販売者ごとの支払い対象と「支払済み（デモ）」の記録、支払いの記録の一覧。
// Recording needs payout_management_access (the API refuses too) and is possible only from the week's payment day.
export function AdminPayoutsPage() {
  const confirm = useConfirm()
  const [page, setPage] = useState(1)
  const [version, setVersion] = useState(0)
  const [data, setData] = useState<AdminPayoutsResponse | null>(null)
  const [loadError, setLoadError] = useState('')
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')
  const [sending, setSending] = useState(false)

  useEffect(() => {
    api
      .get<AdminPayoutsResponse>(`/api/admin/payouts${page > 1 ? `?page=${page}` : ''}`)
      .then((d) => {
        setData(d)
        setLoadError('')
      })
      .catch((e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [page, version])

  const record = async (t: AdminPayoutTarget) => {
    const name = `${t.seller.nickname ?? '（未設定）'} #${t.seller.id}`
    const ok = await confirm({
      message: `支払済み（デモ）として記録しますか？\n${name}：${formatDay(t.week_start)}〜${formatDay(t.week_end)} の販売分 ${t.order_ids.length}件・${yen(t.amount)}\n記録後は取り消せません。デモのため、実際の支払いは行われません。`,
      confirmLabel: '記録する',
      danger: true,
    })
    if (!ok) return
    setSending(true)
    setError('')
    setMessage('')
    try {
      const res = await api.post<{ message: string }>('/api/admin/payouts', {
        seller_id: t.seller.id,
        week_start: t.week_start,
        order_ids: t.order_ids,
      })
      setMessage(res.message)
      setPage(1)
    } catch (e) {
      setError(e instanceof ApiError ? e.message : '記録に失敗しました。')
    } finally {
      setSending(false)
      setVersion((v) => v + 1) // also after a refusal: show what is payable now
    }
  }

  return (
    <>
      <SalesTabs />
      <Alert kind="success">{message}</Alert>
      <Alert kind="error">{error || loadError}</Alert>
      {!data && !loadError && <p className="muted">読み込み中…</p>}
      {data && (
        <>
          <h2>支払い対象（週ごと・販売者ごと）</h2>
          <p className="hint sales-note">
            支払いの区切り（仮）：{data.schedule}。返金の審査中・返金完了の注文は含みません。支払日になると記録できます。
          </p>
          {!data.can_record && <p className="hint sales-note">支払いを記録する権限がないため、閲覧だけできます。</p>}
          <AdminTable headers={['週', '販売者', '注文', '売上分の合計', '支払日', '支払いの記録']}>
            {data.targets.map((t) => (
              <AdminRow key={`${t.week_start}-${t.seller.id}`}>
                <td>
                  {formatDay(t.week_start)}〜{formatDay(t.week_end)}
                </td>
                <td className="break">{userLabel(t.seller)}</td>
                <td>{t.order_ids.length}件</td>
                <td>{yen(t.amount)}</td>
                <td>{formatDay(t.payment_date)} 以降</td>
                <td>
                  {!t.due ? (
                    <span className="badge pending">支払日前</span>
                  ) : data.can_record ? (
                    <button type="button" className="button small" disabled={sending} onClick={() => record(t)}>
                      支払済み（デモ）を記録
                    </button>
                  ) : (
                    <span className="badge pending">未払い</span>
                  )}
                </td>
              </AdminRow>
            ))}
            {data.targets.length === 0 && <AdminEmptyRow>支払いの対象はありません。</AdminEmptyRow>}
          </AdminTable>

          <h2 className="sales-heading">支払いの記録</h2>
          <AdminTable headers={['記録日時', '販売者', '週', '注文', '金額', '記録した運営者']}>
            {data.payouts.map((p) => (
              <AdminRow key={p.id}>
                <td>{formatDateTime(p.paid_at)}</td>
                <td className="break">{userLabel(p.seller)}</td>
                <td>
                  {formatDay(p.week_start)}〜{formatDay(p.week_end)}
                </td>
                <td>{p.orders_count}件</td>
                <td>
                  {yen(p.amount)} <span className="badge ok">支払済み（デモ）</span>
                </td>
                <td className="break">{p.recorded_by}</td>
              </AdminRow>
            ))}
            {data.payouts.length === 0 && <AdminEmptyRow>支払いの記録はまだありません。</AdminEmptyRow>}
          </AdminTable>
          {data.total_pages > 1 && (
            <nav className="pagination">
              <button type="button" className="button secondary small" disabled={data.page <= 1} onClick={() => setPage(data.page - 1)}>
                ← 前へ
              </button>
              <span>
                {data.page} / {data.total_pages}
              </span>
              <button type="button" className="button secondary small" disabled={data.page >= data.total_pages} onClick={() => setPage(data.page + 1)}>
                次へ →
              </button>
            </nav>
          )}
        </>
      )}
    </>
  )
}
