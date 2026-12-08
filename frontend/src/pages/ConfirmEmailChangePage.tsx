import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router'
import { useAuth } from '../auth/AuthContext'
import { Alert } from '../components/Form'
import { api, ApiError } from '../lib/api'

// 新しいメールアドレスに届いたリンクから開く（1-1）。ログインしていなくても開ける。トークンはサーバーへ本文で送る。
export function ConfirmEmailChangePage() {
  const [params] = useSearchParams()
  const token = params.get('token') ?? ''
  const { refresh } = useAuth()
  const [result, setResult] = useState<{ kind: 'success' | 'error'; message: string } | null>(null)

  useEffect(() => {
    api
      .post<{ message: string }>('/api/email_change_confirmation', { token })
      .then((data) => {
        setResult({ kind: 'success', message: data.message })
        refresh().catch(() => {})
      })
      .catch((e: unknown) => setResult({ kind: 'error', message: e instanceof ApiError ? e.message : '確認できませんでした。' }))
  }, [token, refresh])

  return (
    <>
      <h1>メールアドレスの変更</h1>
      <section className="card">
        {!result && <p className="muted">確認しています…</p>}
        {result && <Alert kind={result.kind}>{result.message}</Alert>}
        <Link to="/profile">マイページへ</Link>
      </section>
    </>
  )
}
