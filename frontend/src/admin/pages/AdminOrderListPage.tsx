import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE, REFUND_STATUS_LABELS } from '../../types/refund'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import { ORDER_VIEWING_LABELS, type AdminOrderListResponse } from '../types'

const KEYS = ['order_number', 'program', 'program_id', 'buyer', 'seller', 'buyer_id', 'seller_id', 'purchased_from', 'purchased_to', 'payment_method', 'refund'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AdminOrderListResponse; error?: string }

// 購入・販売履歴（デモ注文）一覧。閲覧専用：注文の変更・取消・返金の操作はありません。
export function AdminOrderListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminOrderListResponse>(`/api/admin/orders${key ? `?${key}` : ''}`)
      .then((data) => setResult({ key, data }))
      .catch((e: unknown) => setResult({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [key])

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
  const clearUserId = (k: 'buyer_id' | 'seller_id' | 'program_id') => {
    const next = { ...readFilters(params), [k]: '' }
    setForm(next)
    apply(next)
  }

  const showEmail = admin?.personal_info_access ?? false
  const data = result?.data
  const userLabel = showEmail ? 'ニックネーム・メール・#ID' : 'ニックネーム・#ID'
  const buyerId = params.get('buyer_id')
  const sellerId = params.get('seller_id')
  const programId = params.get('program_id')

  return (
    <>
      <h1>購入・販売履歴（デモ注文）</h1>
      <p className="hint">デモ注文です。実際の決済は行われていません。閲覧専用で、注文の変更・取消・返金はできません。金額は販売価格だけを表示します。</p>

      {(buyerId || sellerId || programId) && (
        <div className="alert alert-info">
          {programId && (
            <p>
              プログラム #{programId} の注文で絞り込み中{' '}
              <button type="button" className="link-button" onClick={() => clearUserId('program_id')}>解除</button>
            </p>
          )}
          {buyerId && (
            <p>
              購入者 #{buyerId} の購入履歴で絞り込み中{' '}
              <button type="button" className="link-button" onClick={() => clearUserId('buyer_id')}>解除</button>
            </p>
          )}
          {sellerId && (
            <p>
              販売者 #{sellerId} の販売履歴で絞り込み中{' '}
              <button type="button" className="link-button" onClick={() => clearUserId('seller_id')}>解除</button>
            </p>
          )}
        </div>
      )}

      <form className="card form admin-filters order-filters" onSubmit={handleSubmit} noValidate>
        <Field label="注文番号" name="order_number" type="search" maxLength={100} value={form.order_number}
          onChange={(e) => setForm({ ...form, order_number: e.target.value })} />
        <Field label="プログラム名" name="program" type="search" maxLength={100} value={form.program}
          onChange={(e) => setForm({ ...form, program: e.target.value })} />
        <Field label={`購入者（${userLabel}）`} name="buyer" type="search" maxLength={100} value={form.buyer}
          onChange={(e) => setForm({ ...form, buyer: e.target.value })} />
        <Field label={`販売者（${userLabel}）`} name="seller" type="search" maxLength={100} value={form.seller}
          onChange={(e) => setForm({ ...form, seller: e.target.value })} />
        <Field label="購入完了日（から）" name="purchased_from" type="date" value={form.purchased_from}
          onChange={(e) => setForm({ ...form, purchased_from: e.target.value })} />
        <Field label="購入完了日（まで）" name="purchased_to" type="date" value={form.purchased_to}
          onChange={(e) => setForm({ ...form, purchased_to: e.target.value })} />
        <SelectField label="支払い方法" name="payment_method" value={form.payment_method} placeholder="すべて"
          onChange={(e) => setForm({ ...form, payment_method: e.target.value })}
          options={[{ value: 'card', label: 'クレジットカード（デモ）' }, { value: 'konbini', label: 'コンビニ決済（デモ）' }]} />
        <SelectField label="返金の状態" name="refund" value={form.refund} placeholder="すべて"
          onChange={(e) => setForm({ ...form, refund: e.target.value })}
          options={[
            { value: 'none', label: '申請なし' },
            ...Object.entries(REFUND_STATUS_LABELS).map(([value, label]) => ({
              value,
              label: value === 'operator_reviewing' ? `${label}（販売者の期限切れを含む）` : label,
            })),
          ]} />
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
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total}件` : ''}</span>
        <span className="muted">購入完了日時の新しい順</span>
      </div>

      {data && (
        <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
          <table className="admin-table">
            <thead>
              <tr>
                <th>注文番号</th>
                <th>購入完了日時</th>
                <th>プログラム</th>
                <th>購入者</th>
                <th>販売者</th>
                <th>販売価格</th>
                <th>支払い方法</th>
                <th>返金</th>
              </tr>
            </thead>
            <tbody>
              {data.orders.map((o) => (
                <tr key={o.id}>
                  <td>
                    <Link to={`/admin/orders/${o.id}`}>{o.order_number}</Link>
                  </td>
                  <td>{formatDateTime(o.purchased_at)}</td>
                  <td className="break">{o.program_title}</td>
                  <td className="break">
                    {o.buyer ? (
                      <>
                        {o.buyer.nickname ?? '（未設定）'} #{o.buyer.id}
                        {showEmail && o.buyer.email_address && <div className="muted">{o.buyer.email_address}</div>}
                      </>
                    ) : '—'}
                  </td>
                  <td className="break">
                    {o.seller ? (
                      <>
                        {o.seller.nickname ?? '（未設定）'} #{o.seller.id}
                        {showEmail && o.seller.email_address && <div className="muted">{o.seller.email_address}</div>}
                      </>
                    ) : '—'}
                  </td>
                  <td>{formatPrice(o.price) ?? '—'}</td>
                  <td>{o.payment_method_label}</td>
                  <td>
                    {o.refund ? <span className={REFUND_STATUS_BADGE[o.refund.status]}>{o.refund.status_label}</span> : <span className="muted">申請なし</span>}
                    {o.viewing_state !== 'viewable' && <div className="muted">{ORDER_VIEWING_LABELS[o.viewing_state]}</div>}
                  </td>
                </tr>
              ))}
              {data.orders.length === 0 && (
                <tr>
                  <td colSpan={8} className="muted">
                    該当する注文はありません。
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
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
