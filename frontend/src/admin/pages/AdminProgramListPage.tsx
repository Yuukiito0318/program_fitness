import { useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field, SelectField } from '../../components/Form'
import { useLatestQuery } from '../../lib/useLatestQuery'
import { formatPrice, genreOptions, STATUS_BADGE } from '../../types/program'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AdminProgramListResponse } from '../types'
import { CsvExportButton } from '../components/CsvExportButton'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'

const KEYS = ['q', 'seller', 'seller_id', 'status', 'genre', 'price_min', 'price_max', 'created_from', 'created_to', 'published_from', 'published_to'] as const
type Filters = Record<(typeof KEYS)[number], string>
const readFilters = (p: URLSearchParams) => Object.fromEntries(KEYS.map((k) => [k, p.get(k) ?? ''])) as Filters

// 商品管理：販売中・販売停止中・運営の非公開・販売停止・公開終了のプログラム（下書きは含まない）の検索
export function AdminProgramListPage() {
  const { admin } = useAdminAuth()
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [form, setForm] = useState<Filters>(() => readFilters(params))
  const { result, loading } = useLatestQuery<AdminProgramListResponse>(`/api/admin/programs${key ? `?${key}` : ''}`)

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
  const sellerId = params.get('seller_id')

  return (
    <>
      <h1>商品管理</h1>
      <p className="hint">販売中・販売停止中と、運営が非公開・販売停止・公開終了にしたプログラムを確認できます（下書きは表示しません）。不適切なプログラムは、詳細から理由を記録して運営停止にできます。</p>

      {sellerId && (
        <div className="alert alert-info">
          <p>
            販売者 #{sellerId} のプログラムで絞り込み中{' '}
            <button type="button" className="link-button" onClick={() => { const f = { ...readFilters(params), seller_id: '' }; setForm(f); apply(f) }}>
              解除
            </button>
          </p>
        </div>
      )}

      <form className="card form admin-filters order-filters" onSubmit={handleSubmit} noValidate>
        <Field label="プログラム名" name="q" type="search" maxLength={100} value={form.q} onChange={(e) => setForm({ ...form, q: e.target.value })} />
        <Field label={showEmail ? '販売者（ニックネーム・メール・#ID）' : '販売者（ニックネーム・#ID）'} name="seller" type="search" maxLength={100}
          value={form.seller} onChange={(e) => setForm({ ...form, seller: e.target.value })} />
        <SelectField label="状態" name="status" value={form.status} placeholder="すべて" onChange={(e) => setForm({ ...form, status: e.target.value })}
          options={[{ value: 'published', label: '販売中' }, { value: 'suspended', label: '販売停止中' }, { value: 'admin_hidden', label: '非公開（運営）' }, { value: 'admin_suspended', label: '販売停止（運営）' }, { value: 'admin_ended', label: '公開終了（運営）' }]} />
        <SelectField label="ジャンル" name="genre" value={form.genre} placeholder="すべて" onChange={(e) => setForm({ ...form, genre: e.target.value })}
          options={genreOptions()} />
        <Field label="価格（下限・円）" name="price_min" inputMode="numeric" value={form.price_min} onChange={(e) => setForm({ ...form, price_min: e.target.value })} />
        <Field label="価格（上限・円）" name="price_max" inputMode="numeric" value={form.price_max} onChange={(e) => setForm({ ...form, price_max: e.target.value })} />
        <Field label="登録日（から）" name="created_from" type="date" value={form.created_from} onChange={(e) => setForm({ ...form, created_from: e.target.value })} />
        <Field label="登録日（まで）" name="created_to" type="date" value={form.created_to} onChange={(e) => setForm({ ...form, created_to: e.target.value })} />
        <Field label="販売開始日（から）" name="published_from" type="date" value={form.published_from} onChange={(e) => setForm({ ...form, published_from: e.target.value })} />
        <Field label="販売開始日（まで）" name="published_to" type="date" value={form.published_to} onChange={(e) => setForm({ ...form, published_to: e.target.value })} />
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
      <CsvExportButton path="/api/admin/programs" query={key} name="programs" />
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total}件` : ''}</span>
        <span className="muted">登録日時の新しい順</span>
      </div>

      {data && (
        <AdminTable headers={['状態', 'プログラム', 'ジャンル', '販売者', '価格', '購入者', '登録日時', '販売開始']} loading={loading}>
              {data.programs.map((p) => (
                <AdminRow key={p.id}>
                  <td>
                    <span className={STATUS_BADGE[p.status]}>{p.status_label}</span>
                  </td>
                  <td className="break">
                    <Link to={`/admin/programs/${p.id}`}>{p.title}</Link>
                    <div className="muted">#{p.id}</div>
                  </td>
                  <td>{p.genre_label}</td>
                  <td className="break">
                    {p.seller.nickname ?? '（未設定）'} #{p.seller.id}
                    {showEmail && p.seller.email_address && <div className="muted">{p.seller.email_address}</div>}
                  </td>
                  <td>{formatPrice(p.price) ?? '—'}</td>
                  <td>{p.buyers_count}人</td>
                  <td>{formatDateTime(p.created_at)}</td>
                  <td>{p.published_at ? formatDateTime(p.published_at) : <span className="muted">—</span>}</td>
                </AdminRow>
              ))}
              {data.programs.length === 0 && <AdminEmptyRow>該当するプログラムはありません。</AdminEmptyRow>}
        </AdminTable>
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
