import { useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { Alert, Field } from '../components/Form'
import { api, ApiError, type FieldErrors } from '../lib/api'
import type { CurrentUser } from '../types/user'

// メールアドレスの変更（1-1）：今のパスワードを入力して申請 → 新しいアドレスに届いたリンクを開くと切り替わる。
export function EmailChangePage() {
  const { user, setUser } = useAuth()
  const navigate = useNavigate()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string; user: CurrentUser }>('/api/my/email_change', {
        email_address: email,
        current_password: password,
      })
      setUser(data.user)
      navigate('/profile', { state: { flash: data.message } })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('申請できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <p className="meta">
        <Link to="/profile">← マイページ</Link>
      </p>
      <h1>メールアドレスの変更</h1>
      <form className="card form" onSubmit={handleSubmit} noValidate>
        <p className="hint">
          新しいメールアドレスに確認のメールを送ります。メールのリンクを開くと変更が完了します（それまでは今のアドレス {user?.email_address} のままです）。
          変更が完了すると、今のアドレスにもお知らせが届きます。
        </p>
        <Alert kind="error">{message}</Alert>
        <Field label="新しいメールアドレス" name="email_address" type="email" autoComplete="email" value={email}
          onChange={(e) => setEmail(e.target.value)} errors={errors} />
        <Field label="今のパスワード" name="current_password" type="password" autoComplete="current-password" value={password}
          onChange={(e) => setPassword(e.target.value)} errors={errors} />
        <button type="submit" className="button" disabled={busy || !email || !password}>
          {busy ? '送信中…' : '確認のメールを送る'}
        </button>
      </form>
    </>
  )
}
