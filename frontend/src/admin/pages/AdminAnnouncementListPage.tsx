import { useEffect, useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router'
import { Alert, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { formatDateTime } from '../format'
import type { AdminAnnouncementListResponse } from '../types'

type Result = { key: string; data?: AdminAnnouncementListResponse; error?: string }

// お知らせ配信の一覧（N5-N7）。有効な運営者なら誰でも作成・配信・編集できる（N6）。900px 以下はカード表示。
export function AdminAnnouncementListPage() {
  const flash = (useLocation().state as { flash?: string } | null)?.flash
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key

  useEffect(() => {
    api
      .get<AdminAnnouncementListResponse>(`/api/admin/announcements${key ? `?${key}` : ''}`)
      .then((data) => setResult({ key, data }))
      .catch((e: unknown) => setResult({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [key])

  const data = result?.data
  const update = (next: Record<string, string>) => {
    const p = new URLSearchParams()
    Object.entries(next).forEach(([k, v]) => v && p.set(k, v))
    setParams(p)
  }

  return (
    <>
      <div className="page-title-row">
        <h1>お知らせ配信</h1>
        <Link className="button small" to="/admin/announcements/new">
          ＋ 新規作成
        </Link>
      </div>
      <p className="hint">配信すると、利用者全員の「通知」に表示されます（配信後に登録した人にも表示されます）。配信後も編集でき、利用者には最新の内容が表示されます。</p>
      <Alert kind="success">{flash}</Alert>

      <div className="card form admin-filters news-admin-filters">
        <SelectField
          label="状態"
          name="status"
          value={params.get('status') ?? ''}
          onChange={(e) => update({ status: e.target.value })}
          placeholder="すべて"
          options={[
            { value: 'draft', label: '下書き' },
            { value: 'published', label: '配信済み' },
            { value: 'retracted', label: '取り消し済み' },
          ]}
        />
      </div>

      <Alert kind="error">{result?.error}</Alert>
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.total}件` : ''}</span>
        <span className="muted">下書き → 配信日時の新しい順</span>
      </div>

      {data && (
        <AdminTable headers={['状態', 'タイトル', '配信日時', '最終更新']} loading={loading}>
          {data.announcements.map((a) => (
            <AdminRow key={a.id}>
              <td>
                <span className={a.status === 'published' ? 'badge ok' : a.status === 'retracted' ? 'badge ng' : 'badge pending'}>{a.status_label}</span>
              </td>
              <td className="break">
                <Link to={`/admin/announcements/${a.id}`}>{a.title}</Link>
              </td>
              <td>{a.published_at ? formatDateTime(a.published_at) : <span className="muted">—</span>}</td>
              <td>
                {formatDateTime(a.updated_at)}（{a.updated_by}）
                {a.content_updated_at && <div className="muted">配信後に編集あり</div>}
                {a.retracted_at && <div className="muted">配信取り消し：{formatDateTime(a.retracted_at)}</div>}
              </td>
            </AdminRow>
          ))}
          {data.announcements.length === 0 && <AdminEmptyRow>お知らせはありません。</AdminEmptyRow>}
        </AdminTable>
      )}

      {data && data.total_pages > 1 && (
        <nav className="pagination">
          <button type="button" className="button secondary small" disabled={data.page <= 1}
            onClick={() => update({ status: params.get('status') ?? '', page: String(data.page - 1) })}>
            ← 前へ
          </button>
          <span>{data.page} / {data.total_pages}</span>
          <button type="button" className="button secondary small" disabled={data.page >= data.total_pages}
            onClick={() => update({ status: params.get('status') ?? '', page: String(data.page + 1) })}>
            次へ →
          </button>
        </nav>
      )}
    </>
  )
}
