import { useState, type FormEvent } from 'react'
import { Link } from 'react-router'
import { Alert, Field } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'

const MIN_LENGTH = 12

// 運営者が自分のパスワードを変更する（P1）。今のパスワードを確認してから変更し、ほかの端末のログインは解除される（P5）。
export function AdminPasswordChangePage() {
  const [current, setCurrent] = useState('')
  const [password, setPassword] = useState('')
  const [confirmation, setConfirmation] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState<{ kind: 'success' | 'error'; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage(null)
    try {
      const data = await api.patch<{ message: string }>('/api/admin/password', {
        current_password: current,
        password,
        password_confirmation: confirmation,
      })
      setMessage({ kind: 'success', text: data.message })
      setCurrent('')
      setPassword('')
      setConfirmation('')
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage({ kind: 'error', text: err.message })
      } else setMessage({ kind: 'error', text: '変更できませんでした。' })
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin">← ダッシュボード</Link>
      </p>
      <h1>パスワードの変更</h1>
      <form className="card form admin-narrow-form" onSubmit={handleSubmit} noValidate>
        <p className="hint">変更すると、この画面以外の端末のログインは解除されます。パスワードを忘れた場合は、運営者管理の権限を持つ管理者に再設定のメールを依頼してください。</p>
        {message && <Alert kind={message.kind}>{message.text}</Alert>}
        <Field label="今のパスワード" name="current_password" type="password" autoComplete="current-password"
          value={current} onChange={(e) => setCurrent(e.target.value)} errors={errors} />
        <Field label={`新しいパスワード（${MIN_LENGTH}文字以上）`} name="password" type="password" autoComplete="new-password"
          value={password} onChange={(e) => setPassword(e.target.value)} errors={errors} />
        <Field label="新しいパスワード（確認）" name="password_confirmation" type="password" autoComplete="new-password"
          value={confirmation} onChange={(e) => setConfirmation(e.target.value)} errors={errors} />
        <button type="submit" className="button" disabled={busy || !current || !password || !confirmation}>
          {busy ? '変更中…' : 'パスワードを変更する'}
        </button>
      </form>
    </>
  )
}
