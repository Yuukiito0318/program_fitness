import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AuditLogListResponse } from '../types'

const KEYS = ['admin_user_id', 'action_type', 'target_type', 'target_id', 'from', 'to'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AuditLogListResponse; error?: string }

// 運営操作履歴（A3）：運営者・操作の種類・期間・対象で絞り込み。閲覧だけ（変更・削除はできない）。900px 以下はカード表示。
export function AdminAuditLogListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key
  const allowed = admin?.operator_management_access ?? false

  useEffect(() => {
    if (!allowed) return
    api
      .get<AuditLogListResponse>(`/api/admin/audit_logs${key ? `?${key}` : ''}`)
      .then((data) => setResult({ key, data }))
      .catch((e: unknown) => setResult({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [key, allowed])

  if (!allowed) return <Alert kind="error">操作履歴を見る権限がありません（運営者管理の権限が必要です）。</Alert>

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

  const data = result?.data
  const options = data?.filter_options

  return (
    <>
      <h1>運営操作履歴</h1>
      <p className="hint">運営者が、いつ・誰の・どのデータに・何をしたかの記録です。閲覧だけで、変更・削除はできません。</p>

      <form className="card form admin-filters audit-filters" onSubmit={handleSubmit} noValidate>
        <SelectField label="運営者" name="admin_user_id" value={form.admin_user_id} placeholder="すべて"
          onChange={(e) => setForm({ ...form, admin_user_id: e.target.value })}
          options={(options?.admin_users ?? []).map((o) => ({ value: String(o.value), label: o.label }))} />
        <SelectField label="操作の種類" name="action_type" value={form.action_type} placeholder="すべて"
          onChange={(e) => setForm({ ...form, action_type: e.target.value })} options={options?.actions ?? []} />
        <SelectField label="対象" name="target_type" value={form.target_type} placeholder="すべて"
          onChange={(e) => setForm({ ...form, target_type: e.target.value })} options={options?.target_types ?? []} />
        <Field label="対象の ID" name="target_id" inputMode="numeric" placeholder="例：12" value={form.target_id}
          onChange={(e) => setForm({ ...form, target_id: e.target.value })} />
        <Field label="期間（から）" name="from" type="date" value={form.from} onChange={(e) => setForm({ ...form, from: e.target.value })} />
        <Field label="期間（まで）" name="to" type="date" value={form.to} onChange={(e) => setForm({ ...form, to: e.target.value })} />
        <div className="admin-filter-actions">
          <button type="submit" className="button">
            検索
          </button>
          <button type="button" className="button secondary"
            onClick={() => {
              setForm(readFilters(new URLSearchParams()))
              setParams(new URLSearchParams())
            }}>
            クリア
          </button>
        </div>
      </form>

      <Alert kind="error">{result?.error}</Alert>
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total.toLocaleString()}件` : ''}</span>
        <span className="muted">新しい順</span>
      </div>

      {data && (
        <AdminTable headers={['日時', '運営者', '操作', '対象']} loading={loading}>
          {data.audit_logs.map((log) => (
            <AdminRow key={log.id}>
              <td>
                <Link to={`/admin/audit-logs/${log.id}`}>{formatDateTime(log.created_at)}</Link>
              </td>
              <td className="break">{log.admin_user.name}</td>
              <td className="break">{log.action_label}</td>
              <td className="break">{log.target_label ?? <span className="muted">—</span>}</td>
            </AdminRow>
          ))}
          {data.audit_logs.length === 0 && <AdminEmptyRow>該当する履歴はありません。</AdminEmptyRow>}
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
