import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE, REFUND_STATUS_LABELS } from '../../types/refund'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AdminRefundListResponse } from '../types'

const KEYS = ['status', 'program', 'buyer', 'seller', 'requested_from', 'requested_to', 'exception'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AdminRefundListResponse; error?: string }

// 返金審査（デモ）一覧：状態・期間・プログラム・購入者・販売者で検索
export function AdminRefundListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminRefundListResponse>(`/api/admin/refund_requests${key ? `?${key}` : ''}`)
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

  // Display control only: the API also returns 403 without a refund permission.
  if (!admin?.refund_view_access) {
    return (
      <>
        <h1>返金審査</h1>
        <Alert kind="error">返金申請を閲覧する権限がありません。</Alert>
      </>
    )
  }

  const showEmail = admin.personal_info_access
  const data = result?.data
  const userLabel = showEmail ? 'ニックネーム・ID・メール' : 'ニックネーム・ID'

  return (
    <>
      <div className="page-title-row">
        <h1>返金審査（デモ）</h1>
        {admin.refund_decision_access && (
          <Link className="button small secondary" to="/admin/refunds/exception">
            72時間経過後の例外申請を登録
          </Link>
        )}
      </div>
      <p className="hint">デモです。判断しても状態が変わるだけで、実際の返金処理（返金API）は行いません。</p>

      <form className="card form admin-filters refund-filters" onSubmit={handleSubmit} noValidate>
        <SelectField
          label="状態"
          name="status"
          value={form.status}
          onChange={(e) => setForm({ ...form, status: e.target.value })}
          placeholder="すべて"
          options={Object.entries(REFUND_STATUS_LABELS).map(([value, label]) => ({
            value,
            label: value === 'operator_reviewing' ? `${label}（販売者の期限切れを含む）` : label,
          }))}
        />
        <Field label="プログラム名・注文番号" name="program" type="search" maxLength={100} value={form.program}
          onChange={(e) => setForm({ ...form, program: e.target.value })} />
        <Field label={`購入者（${userLabel}）`} name="buyer" type="search" maxLength={100} value={form.buyer}
          onChange={(e) => setForm({ ...form, buyer: e.target.value })} />
        <Field label={`販売者（${userLabel}）`} name="seller" type="search" maxLength={100} value={form.seller}
          onChange={(e) => setForm({ ...form, seller: e.target.value })} />
        <Field label="申請日（から）" name="requested_from" type="date" value={form.requested_from}
          onChange={(e) => setForm({ ...form, requested_from: e.target.value })} />
        <Field label="申請日（まで）" name="requested_to" type="date" value={form.requested_to}
          onChange={(e) => setForm({ ...form, requested_to: e.target.value })} />
        <SelectField
          label="例外申請"
          name="exception"
          value={form.exception}
          onChange={(e) => setForm({ ...form, exception: e.target.value })}
          placeholder="すべて"
          options={[{ value: '1', label: '72時間経過後の例外申請のみ' }]}
        />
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
        <span className="muted">申請日時の新しい順</span>
      </div>

      {data && (
        <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
          <table className="admin-table">
            <thead>
              <tr>
                <th>状態</th>
                <th>No.</th>
                <th>プログラム / 注文番号</th>
                <th>金額</th>
                <th>購入者</th>
                <th>販売者</th>
                <th>申請日時</th>
                <th>販売者の対応期限</th>
              </tr>
            </thead>
            <tbody>
              {data.refund_requests.map((r) => (
                <tr key={r.id}>
                  <td>
                    <span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>
                    {r.direct_review && <div className="muted">販売者未対応</div>}
                    {r.exception && <div className="muted">例外申請</div>}
                  </td>
                  <td>{r.id}</td>
                  <td className="break">
                    <Link to={`/admin/refunds/${r.id}`}>{r.program_title}</Link>
                    <div className="muted">{r.order_number}</div>
                  </td>
                  <td>{formatPrice(r.price) ?? '—'}</td>
                  <td className="break">
                    {r.buyer ? (
                      <>
                        {r.buyer.nickname ?? '（未設定）'} #{r.buyer.id}
                        {showEmail && r.buyer.email_address && <div className="muted">{r.buyer.email_address}</div>}
                      </>
                    ) : '—'}
                  </td>
                  <td className="break">
                    {r.seller ? (
                      <>
                        {r.seller.nickname ?? '（未設定）'} #{r.seller.id}
                        {showEmail && r.seller.email_address && <div className="muted">{r.seller.email_address}</div>}
                      </>
                    ) : '—'}
                  </td>
                  <td>{formatDateTime(r.requested_at)}</td>
                  <td>
                    {formatDateTime(r.seller_deadline_at)}
                    {r.responded && <div className="muted">対応申請あり</div>}
                  </td>
                </tr>
              ))}
              {data.refund_requests.length === 0 && (
                <tr>
                  <td colSpan={8} className="muted">
                    該当する返金申請はありません。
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
