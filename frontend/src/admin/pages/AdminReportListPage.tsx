import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { REPORT_REASONS, REPORT_STATUS_BADGE, REPORT_STATUS_LABELS } from '../../types/report'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AdminReportListResponse } from '../types'

const KEYS = ['status', 'target_kind', 'reason_category', 'created_from', 'created_to', 'reporter', 'reported', 'reporter_id', 'reported_user_id'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AdminReportListResponse; error?: string }

// 通報管理：一覧・検索。処分（レビューの削除・商品の運営停止・ユーザーの停止）は各画面で行う。
export function AdminReportListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminReportListResponse>(`/api/admin/reports${key ? `?${key}` : ''}`)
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
  const clear = (k: 'reporter_id' | 'reported_user_id') => {
    const f = { ...readFilters(params), [k]: '' }
    setForm(f)
    apply(f)
  }

  const showEmail = admin?.personal_info_access ?? false
  const userLabel = showEmail ? 'ニックネーム・メール・#ID' : 'ニックネーム・#ID'
  const data = result?.data
  const reporterId = params.get('reporter_id')
  const reportedId = params.get('reported_user_id')

  const user = (u: AdminReportListResponse['reports'][number]['reporter']) => (
    <>
      {u.nickname ?? '（未設定）'} #{u.id}
      {u.suspended && <span className="badge ng">停止中</span>}
      {showEmail && u.email_address && <div className="muted">{u.email_address}</div>}
    </>
  )

  return (
    <>
      <h1>通報管理</h1>
      <p className="hint">通報を受けても、自動では削除・停止しません。処分はレビュー管理・商品管理・ユーザー管理で行い、ここでは対応状況を記録します。</p>

      {(reporterId || reportedId) && (
        <div className="alert alert-info">
          {reporterId && (
            <p>
              通報者 #{reporterId} の通報で絞り込み中 <button type="button" className="link-button" onClick={() => clear('reporter_id')}>解除</button>
            </p>
          )}
          {reportedId && (
            <p>
              通報されたユーザー #{reportedId} で絞り込み中 <button type="button" className="link-button" onClick={() => clear('reported_user_id')}>解除</button>
            </p>
          )}
        </div>
      )}

      <form className="card form admin-filters order-filters" onSubmit={handleSubmit} noValidate>
        <SelectField label="対応状況" name="status" value={form.status} placeholder="すべて" onChange={(e) => setForm({ ...form, status: e.target.value })}
          options={Object.entries(REPORT_STATUS_LABELS).map(([value, label]) => ({ value, label }))} />
        <SelectField label="対象" name="target_kind" value={form.target_kind} placeholder="すべて" onChange={(e) => setForm({ ...form, target_kind: e.target.value })}
          options={[{ value: 'program', label: 'プログラム' }, { value: 'review', label: 'レビュー' }, { value: 'user', label: 'ユーザー' }]} />
        <SelectField label="理由の種類" name="reason_category" value={form.reason_category} placeholder="すべて" onChange={(e) => setForm({ ...form, reason_category: e.target.value })}
          options={Object.entries(REPORT_REASONS).map(([value, label]) => ({ value, label }))} />
        <Field label={`通報者（${userLabel}）`} name="reporter" type="search" maxLength={100} value={form.reporter} onChange={(e) => setForm({ ...form, reporter: e.target.value })} />
        <Field label={`通報されたユーザー（${userLabel}）`} name="reported" type="search" maxLength={100} value={form.reported} onChange={(e) => setForm({ ...form, reported: e.target.value })} />
        <Field label="通報日（から）" name="created_from" type="date" value={form.created_from} onChange={(e) => setForm({ ...form, created_from: e.target.value })} />
        <Field label="通報日（まで）" name="created_to" type="date" value={form.created_to} onChange={(e) => setForm({ ...form, created_to: e.target.value })} />
        <div className="admin-filter-actions">
          <button type="submit" className="button">
            検索
          </button>
          <button type="button" className="button secondary" onClick={() => { setForm(readFilters(new URLSearchParams())); setParams(new URLSearchParams()) }}>
            クリア
          </button>
        </div>
      </form>

      <Alert kind="error">{result?.error}</Alert>
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total}件` : ''}</span>
        <span className="muted">通報日時の新しい順</span>
      </div>

      {data && (
        <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
          <table className="admin-table">
            <thead>
              <tr>
                <th>対応状況</th>
                <th>No.</th>
                <th>対象</th>
                <th>理由</th>
                <th>通報されたユーザー</th>
                <th>通報者</th>
                <th>通報日時</th>
              </tr>
            </thead>
            <tbody>
              {data.reports.map((r) => (
                <tr key={r.id}>
                  <td>
                    <span className={REPORT_STATUS_BADGE[r.status]}>{r.status_label}</span>
                  </td>
                  <td>{r.id}</td>
                  <td className="break">
                    <Link to={`/admin/reports/${r.id}`}>
                      {r.target_kind_label}：{r.target_label}
                    </Link>
                  </td>
                  <td>{r.reason_label}</td>
                  <td className="break">{user(r.reported_user)}</td>
                  <td className="break">{user(r.reporter)}</td>
                  <td>{formatDateTime(r.created_at)}</td>
                </tr>
              ))}
              {data.reports.length === 0 && (
                <tr>
                  <td colSpan={7} className="muted">
                    該当する通報はありません。
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      )}

      {data && data.total_pages > 1 && (
        <nav className="pagination">
          <button type="button" className="button secondary small" disabled={data.page <= 1} onClick={() => apply(readFilters(params), data.page - 1)}>
            ← 前へ
          </button>
          <span>{data.page} / {data.total_pages}</span>
          <button type="button" className="button secondary small" disabled={data.page >= data.total_pages} onClick={() => apply(readFilters(params), data.page + 1)}>
            次へ →
          </button>
        </nav>
      )}
    </>
  )
}
