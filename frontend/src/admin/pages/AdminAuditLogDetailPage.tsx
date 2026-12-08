import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import type { AuditLogDetail } from '../types'

type Loaded = { id: string; log?: AuditLogDetail; error?: string }

// 運営操作履歴の詳細（A3）：記録した内容をそのまま表示する（閲覧だけ）。
export function AdminAuditLogDetailPage() {
  const { id = '' } = useParams()
  const { admin } = useAdminAuth()
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const allowed = admin?.operator_management_access ?? false

  useEffect(() => {
    if (!allowed) return
    api
      .get<{ audit_log: AuditLogDetail }>(`/api/admin/audit_logs/${id}`)
      .then((data) => setLoaded({ id, log: data.audit_log }))
      .catch((e: unknown) => setLoaded({ id, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, allowed])

  if (!allowed) return <Alert kind="error">操作履歴を見る権限がありません（運営者管理の権限が必要です）。</Alert>
  if (loaded?.id !== id) return <p className="muted">読み込み中…</p>
  const log = loaded.log

  return (
    <>
      <p className="meta">
        <Link to="/admin/audit-logs">← 運営操作履歴</Link>
      </p>
      <h1>操作履歴の詳細</h1>
      <Alert kind="error">{loaded.error}</Alert>
      {log && (
        <section className="card">
          <dl className="details">
            <dt>日時</dt>
            <dd>{formatDateTime(log.created_at)}</dd>
            <dt>運営者</dt>
            <dd>
              <Link to={`/admin/operators/${log.admin_user.id}`}>{log.admin_user.name}</Link>
            </dd>
            <dt>操作</dt>
            <dd>{log.action_label}</dd>
            <dt>対象</dt>
            <dd className="break">
              {log.target_label ? (
                log.target_path ? <Link to={log.target_path}>{log.target_label}</Link> : log.target_label
              ) : (
                <span className="muted">—</span>
              )}
            </dd>
            <dt>IP アドレス</dt>
            <dd>{log.ip_address ?? <span className="muted">—</span>}</dd>
            <dt>記録した内容</dt>
            <dd>
              {Object.keys(log.metadata).length === 0 ? (
                <span className="muted">なし</span>
              ) : (
                <pre className="audit-metadata">{JSON.stringify(log.metadata, null, 2)}</pre>
              )}
            </dd>
          </dl>
        </section>
      )}
    </>
  )
}
