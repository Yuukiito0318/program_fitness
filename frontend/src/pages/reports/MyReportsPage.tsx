import { useEffect, useState } from 'react'
import { Link } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { formatDateTime } from '../../types/program'
import type { MyReport } from '../../types/report'
import '../purchases/refund.css'

// 通報した内容（R7：状況だけ。対応の中身や運営のメモは表示しない。メールは送らない）
export function MyReportsPage() {
  const [reports, setReports] = useState<MyReport[] | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ reports: MyReport[] }>('/api/my/reports')
      .then((d) => setReports(d.reports))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  return (
    <>
      <p className="meta">
        <Link to="/profile">← マイページ</Link>
      </p>
      <h1>通報した内容</h1>
      <p className="hint">運営の対応状況を確認できます。対応の内容はお知らせしていません。通報したことは相手に知らされません。</p>
      <Alert kind="error">{error}</Alert>
      {reports === null && !error && <p className="muted">読み込み中…</p>}
      {reports?.length === 0 && (
        <section className="card">
          <p>通報した内容はありません。</p>
        </section>
      )}
      <ul className="program-list">
        {reports?.map((r) => (
          <li key={r.id} className="card">
            <div className="purchase-head">
              <strong className="break">{r.target_label}</strong>
              <span className={r.status_label === '対応を終えました' ? 'badge ok' : 'badge pending'}>{r.status_label}</span>
            </div>
            <p className="hint">
              {r.target_kind_label} ・ {r.reason_label} ・ {formatDateTime(r.created_at)} に通報
            </p>
          </li>
        ))}
      </ul>
    </>
  )
}
