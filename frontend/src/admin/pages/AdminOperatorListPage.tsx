import { useEffect, useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router'
import { Alert, SelectField } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { AdminEmptyRow, AdminRow, AdminTable } from '../AdminTable'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { formatDateTime } from '../format'
import { OPERATOR_STATUS_BADGE, OPERATOR_STATUS_LABELS, type OperatorRow, type PermissionDefinition } from '../types'

type Result = { key: string; data?: { admin_users: OperatorRow[]; permission_definitions: PermissionDefinition[] }; error?: string }

// 運営者管理の一覧（A1）：名前・メールアドレス・権限・状態（招待中・有効・無効）・最終ログイン。900px 以下はカード表示。
export function AdminOperatorListPage() {
  const { admin } = useAdminAuth()
  const flash = (useLocation().state as { flash?: string } | null)?.flash
  const [params, setParams] = useSearchParams()
  const key = params.toString()
  const [result, setResult] = useState<Result | null>(null)
  const loading = result?.key !== key
  const allowed = admin?.operator_management_access ?? false

  useEffect(() => {
    if (!allowed) return
    api
      .get<NonNullable<Result['data']>>(`/api/admin/admin_users${key ? `?${key}` : ''}`)
      .then((data) => setResult({ key, data }))
      .catch((e: unknown) => setResult({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [key, allowed])

  if (!allowed) return <Alert kind="error">運営者を管理する権限がありません。</Alert>

  const data = result?.data
  const labels = Object.fromEntries((data?.permission_definitions ?? []).map((d) => [d.key, d.label]))

  return (
    <>
      <div className="page-title-row">
        <h1>運営者管理</h1>
        <Link className="button small" to="/admin/operators/new">
          ＋ 運営者を招待
        </Link>
      </div>
      <p className="hint">運営者は削除できません（無効化・有効化のみ）。新しい運営者には招待メールを送り、本人がパスワードを設定します。</p>
      <Alert kind="success">{flash}</Alert>

      <div className="card form admin-filters news-admin-filters">
        <SelectField
          label="状態"
          name="status"
          value={params.get('status') ?? ''}
          onChange={(e) => setParams(e.target.value ? { status: e.target.value } : {})}
          placeholder="すべて"
          options={Object.entries(OPERATOR_STATUS_LABELS).map(([value, label]) => ({ value, label }))}
        />
      </div>

      <Alert kind="error">{result?.error}</Alert>
      <div className="result-head">
        <span>{loading ? '読み込み中…' : data ? `${data.admin_users.length}人` : ''}</span>
        <span className="muted">登録の古い順</span>
      </div>

      {data && (
        <AdminTable headers={['名前', 'メールアドレス', '権限', '状態', '最終ログイン']} loading={loading}>
          {data.admin_users.map((a) => {
            const granted = Object.entries(a.permissions).filter(([, v]) => v).map(([k]) => labels[k] ?? k)
            return (
              <AdminRow key={a.id}>
                <td className="break">
                  <Link to={`/admin/operators/${a.id}`}>{a.name}</Link>
                  {a.myself && <span className="muted">（自分）</span>}
                </td>
                <td className="break">{a.email_address}</td>
                <td className="break">{granted.length ? granted.join('・') : <span className="muted">なし（閲覧のみ）</span>}</td>
                <td>
                  <span className={OPERATOR_STATUS_BADGE[a.status]}>{OPERATOR_STATUS_LABELS[a.status]}</span>
                </td>
                <td>{a.last_login_at ? formatDateTime(a.last_login_at) : <span className="muted">—</span>}</td>
              </AdminRow>
            )
          })}
          {data.admin_users.length === 0 && <AdminEmptyRow>該当する運営者はいません。</AdminEmptyRow>}
        </AdminTable>
      )}
    </>
  )
}
