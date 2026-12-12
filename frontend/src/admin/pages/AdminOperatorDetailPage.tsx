import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation, useParams } from 'react-router'
import { Alert, Field, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { PermissionCheckboxes } from '../components/PermissionCheckboxes'
import { formatDateTime } from '../format'
import { OPERATOR_STATUS_BADGE, OPERATOR_STATUS_LABELS, type OperatorDetail, type PermissionDefinition } from '../types'
import { useConfirm } from '../../components/confirm'

type Data = { admin_user: OperatorDetail; permission_definitions: PermissionDefinition[] }
type Loaded = { key: string; data?: Data; error?: string }

// 運営者の詳細（A1-A7）：名前・権限の変更、招待の再送、無効化（理由必須・確認）、有効化、無効化の履歴、操作履歴への導線。
// 自分自身・最後の1人に対してできない操作は押せず、理由を表示する（サーバーでも確認する）。
export function AdminOperatorDetailPage() {
  const { id = '' } = useParams()
  const { admin } = useAdminAuth()
  const location = useLocation()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState((location.state as { flash?: string } | null)?.flash ?? '')
  const allowed = admin?.operator_management_access ?? false

  useEffect(() => {
    if (!allowed) return
    api
      .get<Data>(`/api/admin/admin_users/${id}`)
      .then((data) => setLoaded({ key, data }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key, allowed])

  if (!allowed) return <Alert kind="error">運営者を管理する権限がありません。</Alert>
  const data = loaded?.data
  if (!loaded || (!data && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!data) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/operators">運営者管理へ</Link>
      </>
    )
  }

  const a = data.admin_user
  const done = (message: string) => {
    setFlash(message)
    setVersion((v) => v + 1)
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin/operators">← 運営者管理</Link>
      </p>
      <div className="page-title-row">
        <h1>
          {a.name}
          {a.myself && <span className="muted">（自分）</span>}
        </h1>
        <span className={OPERATOR_STATUS_BADGE[a.status]}>{OPERATOR_STATUS_LABELS[a.status]}</span>
      </div>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <h2>アカウント</h2>
        <dl className="details">
          <dt>メールアドレス</dt>
          <dd className="break">{a.email_address}</dd>
          <dt>最終ログイン</dt>
          <dd>{a.last_login_at ? formatDateTime(a.last_login_at) : <span className="muted">—</span>}</dd>
          <dt>登録</dt>
          <dd>
            {formatDateTime(a.created_at)}
            {a.invited_by && `（${a.invited_by} が招待）`}
          </dd>
          <dt>パスワード</dt>
          <dd>
            {a.password_set_at ? `設定済み（${formatDateTime(a.password_set_at)}）` : '未設定（招待中）'}
          </dd>
          {a.status === 'disabled' && (
            <>
              <dt>無効にした理由</dt>
              <dd className="pre-wrap">{a.disabled_reason}</dd>
            </>
          )}
        </dl>
        <Link className="button secondary small" to={`/admin/audit-logs?admin_user_id=${a.id}`}>
          この運営者の操作履歴
        </Link>
      </section>

      {a.status === 'invited' && <InvitationCard operator={a} onDone={done} />}
      {a.status !== 'invited' && <PasswordResetCard operator={a} onDone={done} />}
      <EditForm key={key} operator={a} definitions={data.permission_definitions} onDone={done} />
      {a.status === 'disabled' ? <EnableForm operator={a} onDone={done} /> : <DisableForm operator={a} onDone={done} />}

      <section className="card">
        <h2>招待・無効化・有効化の履歴</h2>
        {a.history.length === 0 ? (
          <p className="muted">履歴はありません。</p>
        ) : (
          <ul className="history">
            {a.history.map((h) => (
              <li key={h.id}>
                <div>
                  <strong>{h.action_label}</strong> {formatDateTime(h.at)}（{h.by}）
                </div>
                {h.reason && <div className="pre-wrap">理由：{h.reason}</div>}
              </li>
            ))}
          </ul>
        )}
      </section>
    </>
  )
}

function InvitationCard({ operator: a, onDone }: { operator: OperatorDetail; onDone: (m: string) => void }) {
  const confirm = useConfirm()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const resend = async () => {
    if (!(await confirm({ message: `${a.name} さんに招待メールを再送しますか？\n前に送ったリンクは使えなくなります。`, confirmLabel: '再送する' }))) return
    setBusy(true)
    try {
      const data = await api.post<{ message: string }>(`/api/admin/admin_users/${a.id}/resend_invitation`)
      onDone(data.message)
    } catch (e) {
      setMessage(e instanceof ApiError ? e.message : '再送できませんでした。')
    } finally {
      setBusy(false)
    }
  }
  return (
    <section className="card">
      <h2>招待中</h2>
      <p>
        本人がパスワードを設定するまで、ログインできません。
        {a.invitation_expires_at && `リンクの有効期限：${formatDateTime(a.invitation_expires_at)}`}
      </p>
      <Alert kind="error">{message}</Alert>
      <button type="button" className="button secondary small" onClick={resend} disabled={busy || a.status !== 'invited'}>
        招待メールを再送
      </button>
    </section>
  )
}

// パスワード再設定のメール（P2・P3）。無効・招待中・自分自身には送れず、理由を表示する（サーバーでも確認する）。
function PasswordResetCard({ operator: a, onDone }: { operator: OperatorDetail; onDone: (m: string) => void }) {
  const confirm = useConfirm()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const blocked = a.cannot_send_password_reset
  const send = async () => {
    if (!(await confirm({ message: `${a.name} さんにパスワード再設定のメールを送りますか？\n前に送った再設定のリンクは使えなくなります。`, confirmLabel: 'メールを送る' }))) return
    setBusy(true)
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/admin/admin_users/${a.id}/send_password_reset`)
      onDone(data.message)
    } catch (e) {
      setMessage(e instanceof ApiError ? e.message : '送信できませんでした。')
    } finally {
      setBusy(false)
    }
  }
  return (
    <section className="card">
      <h2>パスワードの再設定</h2>
      <p className="hint">
        本人がパスワードを忘れたときに、再設定のリンク（有効期限24時間・1回だけ使える）をメールで送ります。管理者がパスワードを入力・閲覧することはありません。
        {a.password_reset_sent_at && `最後に送った日時：${formatDateTime(a.password_reset_sent_at)}`}
      </p>
      {blocked ? (
        <Alert kind="info">
          {blocked.map((b) => (
            <p key={b}>{b}</p>
          ))}
        </Alert>
      ) : (
        <>
          <Alert kind="error">{message}</Alert>
          <button type="button" className="button secondary small" onClick={send} disabled={busy}>
            パスワード再設定のメールを送る
          </button>
        </>
      )}
    </section>
  )
}

function EditForm({ operator: a, definitions, onDone }: {
  operator: OperatorDetail
  definitions: PermissionDefinition[]
  onDone: (m: string) => void
}) {
  const [name, setName] = useState(a.name)
  const [permissions, setPermissions] = useState<Record<string, boolean>>(a.permissions)
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const changed = name !== a.name || definitions.some((d) => (permissions[d.key] ?? false) !== (a.permissions[d.key] ?? false))

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.patch<{ message: string }>(`/api/admin/admin_users/${a.id}`, { name, permissions })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('保存できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form" onSubmit={handleSubmit} noValidate>
      <h2>名前・権限</h2>
      <Alert kind="error">{message}</Alert>
      <Field label="名前（必須）" name="name" maxLength={50} value={name} onChange={(e) => setName(e.target.value)} errors={errors} />
      <PermissionCheckboxes
        definitions={definitions}
        value={permissions}
        onChange={setPermissions}
        locked={{ operator_management_access: a.cannot_remove_management }}
      />
      <button type="submit" className="button" disabled={busy || !changed || !name.trim()}>
        {busy ? '保存中…' : '保存する'}
      </button>
    </form>
  )
}

function DisableForm({ operator: a, onDone }: { operator: OperatorDetail; onDone: (m: string) => void }) {
  const confirm = useConfirm()
  const [reason, setReason] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const blocked = a.cannot_disable

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: `${a.name} さんを無効にしますか？\nすぐにログインできなくなり、ログイン中の画面も使えなくなります。`, confirmLabel: '無効にする', danger: true }))) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/admin/admin_users/${a.id}/disable`, { reason })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('無効にできませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>無効にする</h2>
      <p className="hint">運営者は削除できません。無効にすると、すぐにログイン・操作ができなくなります（あとで有効に戻せます）。</p>
      {blocked ? (
        <Alert kind="info">
          {blocked.map((b) => (
            <p key={b}>{b}</p>
          ))}
        </Alert>
      ) : (
        <>
          <Alert kind="error">{message}</Alert>
          <TextAreaField
            label="無効にする理由（必須）"
            name="reason"
            rows={3}
            maxLength={1000}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            errors={errors}
            hint="操作履歴に記録されます。"
          />
          <button type="submit" className="button danger-solid" disabled={busy || !reason.trim()}>
            {busy ? '処理中…' : '無効にする'}
          </button>
        </>
      )}
    </form>
  )
}

function EnableForm({ operator: a, onDone }: { operator: OperatorDetail; onDone: (m: string) => void }) {
  const confirm = useConfirm()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const enable = async () => {
    if (!(await confirm({ message: `${a.name} さんを有効に戻しますか？`, confirmLabel: '有効に戻す' }))) return
    setBusy(true)
    try {
      const data = await api.post<{ message: string }>(`/api/admin/admin_users/${a.id}/enable`)
      onDone(data.message)
    } catch (e) {
      setMessage(e instanceof ApiError ? e.message : '有効にできませんでした。')
    } finally {
      setBusy(false)
    }
  }
  return (
    <section className="card">
      <h2>無効中</h2>
      <p>
        {a.disabled_at && `${formatDateTime(a.disabled_at)} から無効です。`}
        有効に戻すと、またログインできるようになります（招待中のままの場合は、パスワードの設定が必要です）。
      </p>
      <Alert kind="error">{message}</Alert>
      <button type="button" className="button" onClick={enable} disabled={busy}>
        有効にする
      </button>
    </section>
  )
}
