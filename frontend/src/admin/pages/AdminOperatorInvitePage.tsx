import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router'
import { Alert, Field } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { useAdminAuth } from '../auth/AdminAuthContext'
import { PermissionCheckboxes } from '../components/PermissionCheckboxes'
import type { OperatorDetail, PermissionDefinition } from '../types'

// 運営者の招待（A2）：名前・メールアドレス・権限を入力すると、本人にパスワード設定のリンク（期限つき）をメールで送る。
// 管理者がパスワードを入力・閲覧することはない。
export function AdminOperatorInvitePage() {
  const { admin } = useAdminAuth()
  const navigate = useNavigate()
  const [definitions, setDefinitions] = useState<PermissionDefinition[] | null>(null)
  const [name, setName] = useState('')
  const [email, setEmail] = useState('')
  const [permissions, setPermissions] = useState<Record<string, boolean>>({})
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const allowed = admin?.operator_management_access ?? false

  useEffect(() => {
    if (!allowed) return
    api
      .get<{ permission_definitions: PermissionDefinition[] }>('/api/admin/admin_users')
      .then((data) => setDefinitions(data.permission_definitions))
      .catch((e: unknown) => setMessage(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [allowed])

  if (!allowed) return <Alert kind="error">運営者を管理する権限がありません。</Alert>

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string; admin_user: OperatorDetail }>('/api/admin/admin_users', {
        name,
        email_address: email,
        permissions,
      })
      navigate(`/admin/operators/${data.admin_user.id}`, { state: { flash: data.message } })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('招待できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin/operators">← 運営者管理</Link>
      </p>
      <h1>運営者を招待</h1>
      <form className="card form" onSubmit={handleSubmit} noValidate>
        <p className="hint">
          招待すると、本人にパスワード設定のリンクをメールで送ります（リンクの有効期限は24時間）。本人がパスワードを設定するまでは、ログインできません。
        </p>
        <Alert kind="error">{message}</Alert>
        <Field label="名前（必須）" name="name" maxLength={50} value={name} onChange={(e) => setName(e.target.value)} errors={errors} />
        <Field
          label="メールアドレス（必須）"
          name="email_address"
          type="email"
          autoComplete="off"
          maxLength={255}
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          errors={errors}
          hint="ログインに使うアドレスです。招待後の変更はできません。"
        />
        {definitions && <PermissionCheckboxes definitions={definitions} value={permissions} onChange={setPermissions} />}
        <button type="submit" className="button" disabled={busy || !name.trim() || !email.trim()}>
          {busy ? '送信中…' : '招待メールを送る'}
        </button>
      </form>
    </>
  )
}
