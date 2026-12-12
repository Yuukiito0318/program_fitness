import { Link, useLocation, useSearchParams } from 'react-router'
import { Alert, SelectField } from '../../components/Form'
import { useLatestQuery } from '../../lib/useLatestQuery'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { formatDateTime } from '../format'
import type { AdminAnnouncement, AdminAnnouncementListResponse } from '../types'

const DELIVERY_BADGE: Record<AdminAnnouncement['delivery_status'], string> = {
  draft: 'badge pending',
  scheduled: 'badge pending',
  delivering: 'badge ok',
  ended: 'badge',
  retracted: 'badge ng',
}

// お知らせ配信の一覧（N5-N7）。有効な運営者なら誰でも作成・配信・編集できる（N6）。900px 以下はカード表示。
// 4-5: 状態は 下書き・予約中・配信中・終了・取り消し済み。配信対象と配信期間も表示する。
export function AdminAnnouncementListPage() {
  const flash = (useLocation().state as { flash?: string } | null)?.flash
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const { result, loading } = useLatestQuery<AdminAnnouncementListResponse>(`/api/admin/announcements${key ? `?${key}` : ''}`)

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
      <p className="hint">配信すると、配信対象の人の「通知」に配信期間のあいだ表示されます（配信後に登録した人・対象になった人にも表示されます）。配信後も編集でき、利用者には最新の内容が表示されます。</p>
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
            { value: 'scheduled', label: '予約中' },
            { value: 'delivering', label: '配信中' },
            { value: 'ended', label: '終了' },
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
        <AdminTable headers={['状態', 'タイトル', '配信対象', '配信日時・期間', '最終更新']} loading={loading}>
          {data.announcements.map((a) => (
            <AdminRow key={a.id}>
              <td>
                <span className={DELIVERY_BADGE[a.delivery_status]}>{a.delivery_status_label}</span>
              </td>
              <td className="break">
                <Link to={`/admin/announcements/${a.id}`}>{a.title}</Link>
              </td>
              <td>{a.audience_label}</td>
              <td>
                {a.published_at ? formatDateTime(a.published_at) : <span className="muted">未配信</span>}
                {a.starts_at && <div className="muted">開始：{formatDateTime(a.starts_at)}</div>}
                {a.ends_at && <div className="muted">終了：{formatDateTime(a.ends_at)}</div>}
              </td>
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
