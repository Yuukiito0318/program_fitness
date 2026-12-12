import { useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { useLatestQuery } from '../../lib/useLatestQuery'
import { PAYOUT_STATUS_BADGE, PAYOUT_STATUS_LABELS, yen } from '../../types/sales'
import { CsvExportButton } from '../components/CsvExportButton'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { SalesTabs } from '../components/SalesTabs'
import { formatDateTime } from '../format'
import type { AdminSalesResponse } from '../types'

const KEYS = ['order_number', 'seller', 'payout_status'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters

// 決済・売上・支払い：注文ごとの販売価格・運営手数料・売上分・支払いの状態（閲覧専用・デモ）
export function AdminSalesPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const { result, loading } = useLatestQuery<AdminSalesResponse>(`/api/admin/sales${key ? `?${key}` : ''}`)

  const apply = (filters: Filters, page = 1) => {
    const next = new URLSearchParams()
    for (const k of KEYS) if (filters[k].trim()) next.set(k, filters[k].trim())
    if (page > 1) next.set('page', String(page))
    setParams(next)
  }
  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    apply(form)
  }

  const showEmail = admin?.personal_info_access ?? false
  const data = result?.data

  return (
    <>
      <SalesTabs />
      <form className="card form admin-filters order-filters" onSubmit={handleSubmit} noValidate>
        <Field label="注文番号" name="order_number" type="search" maxLength={100} value={form.order_number}
          onChange={(e) => setForm({ ...form, order_number: e.target.value })} />
        <Field label={`販売者（${showEmail ? 'ニックネーム・メール・#ID' : 'ニックネーム・#ID'}）`} name="seller" type="search" maxLength={100}
          value={form.seller} onChange={(e) => setForm({ ...form, seller: e.target.value })} />
        <SelectField label="支払いの状態" name="payout_status" value={form.payout_status} placeholder="すべて"
          onChange={(e) => setForm({ ...form, payout_status: e.target.value })}
          options={Object.entries(PAYOUT_STATUS_LABELS).map(([value, label]) => ({ value, label }))} />
        <div className="admin-filter-actions">
          <button type="submit" className="button">
            検索
          </button>
          <button
            type="button"
            className="button secondary"
            onClick={() => {
              setForm(readFilters(new URLSearchParams()))
              setParams(new URLSearchParams())
            }}
          >
            クリア
          </button>
        </div>
      </form>

      <Alert kind="error">{result?.error}</Alert>
      <CsvExportButton path="/api/admin/sales" query={key} name="sales" />
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total}件` : ''}</span>
        <span className="muted">購入完了日時の新しい順</span>
      </div>
      {data && (
        <p className="hint sales-note">
          合計（返金完了を除く）：販売価格 {yen(data.totals.price)} ・ 運営手数料 {yen(data.totals.platform_fee)} ・ 売上分{' '}
          {yen(data.totals.seller_share)} ・ 決済手数料 未確定
        </p>
      )}

      {data && (
        <AdminTable headers={['注文番号', '購入完了日時', '販売者', '販売価格', '運営手数料', '売上分', '支払いの状態']} loading={loading}>
          {data.orders.map((o) => (
            <AdminRow key={o.id}>
              <td>
                <Link to={`/admin/orders/${o.id}`}>{o.order_number}</Link>
              </td>
              <td>{formatDateTime(o.purchased_at)}</td>
              <td className="break">
                {o.seller ? (
                  <>
                    {o.seller.nickname ?? '（未設定）'} #{o.seller.id}
                    {showEmail && o.seller.email_address && <div className="muted">{o.seller.email_address}</div>}
                  </>
                ) : '—'}
              </td>
              <td>{yen(o.price)}</td>
              <td>{yen(o.platform_fee)}</td>
              <td>{yen(o.seller_share)}</td>
              <td>
                <span className={PAYOUT_STATUS_BADGE[o.payout_status]}>{o.payout_status_label}</span>
                {o.paid_at && <div className="muted">{formatDateTime(o.paid_at)}</div>}
                {o.refunded_after_payment && <div className="muted">支払いの後に返金完了</div>}
              </td>
            </AdminRow>
          ))}
          {data.orders.length === 0 && <AdminEmptyRow>該当する注文はありません。</AdminEmptyRow>}
        </AdminTable>
      )}

      {data && data.total_pages > 1 && (
        <nav className="pagination">
          <button type="button" className="button secondary small" disabled={data.page <= 1}
            onClick={() => apply(readFilters(params), data.page - 1)}>
            ← 前へ
          </button>
          <span>{data.page} / {data.total_pages}</span>
          <button type="button" className="button secondary small" disabled={data.page >= data.total_pages}
            onClick={() => apply(readFilters(params), data.page + 1)}>
            次へ →
          </button>
        </nav>
      )}
    </>
  )
}
