import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { StarDisplay } from '../../components/Stars'
import { api, ApiError } from '../../lib/api'
import { REVIEW_STATUS_BADGE, REVIEW_STATUS_LABELS } from '../../types/review'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AdminReviewListResponse } from '../types'

const KEYS = ['program', 'program_id', 'author', 'author_id', 'seller', 'rating', 'status', 'posted_from', 'posted_to'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters
type Result = { key: string; data?: AdminReviewListResponse; error?: string }

// レビュー管理：一覧・検索（運営は削除のみ。非表示・再表示の機能はありません）
export function AdminReviewListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminReviewListResponse>(`/api/admin/reviews${key ? `?${key}` : ''}`)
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
  const userLabel = showEmail ? 'ニックネーム・メール' : 'ニックネーム'
  const data = result?.data
  const authorId = params.get('author_id')
  const programId = params.get('program_id')

  return (
    <>
      <h1>レビュー管理</h1>
      <p className="hint">違反レビューは、削除理由を記録して削除します（記録は残ります。元に戻す機能はありません）。</p>

      {authorId && (
        <div className="alert alert-info">
          <p>
            投稿者 #{authorId} のレビューで絞り込み中{' '}
            <button type="button" className="link-button" onClick={() => { const f = { ...readFilters(params), author_id: '' }; setForm(f); apply(f) }}>
              解除
            </button>
          </p>
        </div>
      )}

      {programId && (
        <div className="alert alert-info">
          <p>
            プログラム #{programId} のレビューで絞り込み中{' '}
            <button type="button" className="link-button" onClick={() => { const f = { ...readFilters(params), program_id: '' }; setForm(f); apply(f) }}>
              解除
            </button>
          </p>
        </div>
      )}

      <form className="card form admin-filters order-filters" onSubmit={handleSubmit} noValidate>
        <Field label="プログラム名" name="program" type="search" maxLength={100} value={form.program}
          onChange={(e) => setForm({ ...form, program: e.target.value })} />
        <Field label={`投稿者（${userLabel}）`} name="author" type="search" maxLength={100} value={form.author}
          onChange={(e) => setForm({ ...form, author: e.target.value })} />
        <Field label={`販売者（${userLabel}）`} name="seller" type="search" maxLength={100} value={form.seller}
          onChange={(e) => setForm({ ...form, seller: e.target.value })} />
        <SelectField label="星" name="rating" value={form.rating} placeholder="すべて"
          onChange={(e) => setForm({ ...form, rating: e.target.value })}
          options={[5, 4, 3, 2, 1].map((v) => ({ value: String(v), label: `★${v}` }))} />
        <SelectField label="状態" name="status" value={form.status} placeholder="すべて"
          onChange={(e) => setForm({ ...form, status: e.target.value })}
          options={Object.entries(REVIEW_STATUS_LABELS).map(([value, label]) => ({ value, label }))} />
        <Field label="投稿日（から）" name="posted_from" type="date" value={form.posted_from}
          onChange={(e) => setForm({ ...form, posted_from: e.target.value })} />
        <Field label="投稿日（まで）" name="posted_to" type="date" value={form.posted_to}
          onChange={(e) => setForm({ ...form, posted_to: e.target.value })} />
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
        <span className="muted">投稿日時の新しい順</span>
      </div>

      {data && (
        <div className={loading ? 'table-wrap is-loading' : 'table-wrap'}>
          <table className="admin-table">
            <thead>
              <tr>
                <th>状態</th>
                <th>星</th>
                <th>本文</th>
                <th>プログラム</th>
                <th>投稿者</th>
                <th>販売者</th>
                <th>投稿日時</th>
              </tr>
            </thead>
            <tbody>
              {data.reviews.map((r) => (
                <tr key={r.id}>
                  <td>
                    <span className={REVIEW_STATUS_BADGE[r.status]}>{r.status_label}</span>
                  </td>
                  <td>
                    <StarDisplay rating={r.rating} />
                  </td>
                  <td className="break">
                    <Link to={`/admin/reviews/${r.id}`}>{r.body.length > 40 ? `${r.body.slice(0, 40)}…` : r.body}</Link>
                  </td>
                  <td className="break">{r.program_title}</td>
                  <td className="break">
                    {r.author ? (
                      <>
                        {r.author.nickname ?? '（未設定）'} #{r.author.id}
                        {showEmail && r.author.email_address && <div className="muted">{r.author.email_address}</div>}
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
                  <td>
                    {formatDateTime(r.created_at)}
                    {r.edited_at && <div className="muted">編集済み</div>}
                  </td>
                </tr>
              ))}
              {data.reviews.length === 0 && (
                <tr>
                  <td colSpan={7} className="muted">
                    該当するレビューはありません。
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
