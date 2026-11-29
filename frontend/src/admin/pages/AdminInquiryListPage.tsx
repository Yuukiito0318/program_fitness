import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { INQUIRY_CATEGORY_LABELS, INQUIRY_STATUS_BADGE, INQUIRY_STATUS_LABELS } from '../../types/inquiry'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AdminInquiryListResponse } from '../types'

const KEYS = ['q', 'status', 'category', 'received_from', 'received_to'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AdminInquiryListResponse; error?: string }

// 問い合わせ一覧（仕様：未対応・対応中・対応済みで管理し、カテゴリー、受信日、ユーザー情報で検索する）
export function AdminInquiryListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminInquiryListResponse>(`/api/admin/inquiries${key ? `?${key}` : ''}`)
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

  const showEmail = admin?.personal_info_access ?? false
  const data = result?.data

  // Display control only: the API also returns 403 without the inquiry management permission.
  if (!admin?.inquiry_management_access) {
    return (
      <>
        <h1>お問い合わせ管理</h1>
        <Alert kind="error">お問い合わせ管理の権限がないため、お問い合わせを閲覧できません。</Alert>
      </>
    )
  }

  return (
    <>
      <h1>お問い合わせ管理</h1>

      <form className="card form admin-filters inquiry-filters" onSubmit={handleSubmit} noValidate>
        <Field
          label={showEmail ? '件名・名前・メールアドレス' : '件名・ニックネーム・名前'}
          name="q"
          type="search"
          maxLength={100}
          value={form.q}
          onChange={(e) => setForm({ ...form, q: e.target.value })}
        />
        <SelectField
          label="対応状況"
          name="status"
          value={form.status}
          onChange={(e) => setForm({ ...form, status: e.target.value })}
          placeholder="すべて"
          options={Object.entries(INQUIRY_STATUS_LABELS).map(([value, label]) => ({ value, label }))}
        />
        <SelectField
          label="種類"
          name="category"
          value={form.category}
          onChange={(e) => setForm({ ...form, category: e.target.value })}
          placeholder="すべて"
          options={Object.entries(INQUIRY_CATEGORY_LABELS).map(([value, label]) => ({ value, label }))}
        />
        <Field
          label="受信日（から）"
          name="received_from"
          type="date"
          value={form.received_from}
          onChange={(e) => setForm({ ...form, received_from: e.target.value })}
        />
        <Field
          label="受信日（まで）"
          name="received_to"
          type="date"
          value={form.received_to}
          onChange={(e) => setForm({ ...form, received_to: e.target.value })}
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
        <span className="muted">受信日時の新しい順</span>
      </div>

      {data && (
        <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
          <table className="admin-table">
            <thead>
              <tr>
                <th>状況</th>
                <th>No.</th>
                <th>件名</th>
                <th>種類</th>
                <th>利用者</th>
                <th>受信日時</th>
                <th>担当者</th>
              </tr>
            </thead>
            <tbody>
              {data.inquiries.map((i) => (
                <tr key={i.id}>
                  <td>
                    <span className={INQUIRY_STATUS_BADGE[i.status]}>{INQUIRY_STATUS_LABELS[i.status]}</span>
                  </td>
                  <td>{i.id}</td>
                  <td className="break">
                    <Link to={`/admin/inquiries/${i.id}`}>{i.subject}</Link>
                  </td>
                  <td>{INQUIRY_CATEGORY_LABELS[i.category]}</td>
                  <td className="break">
                    {i.source === 'guest' ? (
                      <>
                        <span className="badge pending">ログインなし</span> {i.contact_name ?? '（名前なし）'}
                        {showEmail && i.contact_email && <div className="muted">{i.contact_email}</div>}
                      </>
                    ) : (
                      <>
                        {i.user?.nickname ?? '（未設定）'}
                        {showEmail && i.user?.email_address && <div className="muted">{i.user.email_address}</div>}
                      </>
                    )}
                  </td>
                  <td>{formatDateTime(i.created_at)}</td>
                  <td>{i.assigned_admin?.name ?? <span className="muted">未設定</span>}</td>
                </tr>
              ))}
              {data.inquiries.length === 0 && (
                <tr>
                  <td colSpan={7} className="muted">
                    該当するお問い合わせはありません。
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
