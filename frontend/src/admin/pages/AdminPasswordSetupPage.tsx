import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router'
import { Alert, Field } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDateTime } from '../format'

type Info = { admin_user: { name: string; email_address: string; expires_at: string }; password_min_length: number }
type State = { status: 'checking' } | { status: 'invalid'; message: string } | { status: 'ready'; info: Info } | { status: 'done'; message: string }

const MODES = {
  invitation: { api: '/api/admin/password_setup', title: '運営画面のパスワード設定', lead: 'のパスワードを設定します。', submit: 'パスワードを設定する' },
  reset: { api: '/api/admin/password_reset', title: '運営画面のパスワード再設定', lead: 'の新しいパスワードを設定します。', submit: '新しいパスワードを設定する' },
} as const

// 招待のリンク（A2）・パスワード再設定のリンク（P2）から開くパスワード設定。ログインしていなくても開ける。
// 期限切れ・使用済み・再送前のリンクは使えない。The token stays in the browser URL and is sent to the server only in the
// request body.
export function AdminPasswordSetupPage({ mode = 'invitation' }: { mode?: keyof typeof MODES }) {
  const config = MODES[mode]
  const [params] = useSearchParams()
  const token = params.get('token') ?? ''
  const [state, setState] = useState<State>({ status: 'checking' })
  const [password, setPassword] = useState('')
  const [confirmation, setConfirmation] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    api
      .post<Info>(`${config.api}/verify`, { token })
      .then((info) => setState({ status: 'ready', info }))
      .catch((e: unknown) => setState({ status: 'invalid', message: e instanceof ApiError ? e.message : 'リンクを確認できませんでした。' }))
  }, [token, config.api])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(config.api, {
        token,
        password,
        password_confirmation: confirmation,
      })
      setState({ status: 'done', message: data.message })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
        if (err.payload.code === 'invalid_link') setState({ status: 'invalid', message: err.message })
      } else setMessage('設定できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="admin admin-login admin-password-setup">
      <h1>{config.title}</h1>
      {state.status === 'checking' && <p className="muted">読み込み中…</p>}
      {state.status === 'invalid' && (
        <section className="card">
          <Alert kind="error">{state.message}</Alert>
          <p className="hint">リンクは、有効期限が過ぎたとき・{mode === 'reset' ? 'メールが再送されたとき' : '招待が再送されたとき'}・パスワードを設定したあとは使えません。</p>
          <Link to="/admin/login">運営者ログインへ</Link>
        </section>
      )}
      {state.status === 'done' && (
        <section className="card">
          <Alert kind="success">{state.message}</Alert>
          <Link className="button" to="/admin/login">
            運営者ログインへ
          </Link>
        </section>
      )}
      {state.status === 'ready' && (
        <form className="card form" onSubmit={handleSubmit} noValidate>
          <p>
            {state.info.admin_user.name} さん（{state.info.admin_user.email_address}）{config.lead}
          </p>
          <p className="hint">リンクの有効期限：{formatDateTime(state.info.admin_user.expires_at)}</p>
          <Alert kind="error">{message}</Alert>
          <Field
            label={`パスワード（${state.info.password_min_length}文字以上）`}
            name="password"
            type="password"
            autoComplete="new-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            errors={errors}
          />
          <Field
            label="パスワード（確認）"
            name="password_confirmation"
            type="password"
            autoComplete="new-password"
            value={confirmation}
            onChange={(e) => setConfirmation(e.target.value)}
            errors={errors}
          />
          <button type="submit" className="button" disabled={busy || !password || !confirmation}>
            {busy ? '設定中…' : config.submit}
          </button>
        </form>
      )}
    </div>
  )
}
