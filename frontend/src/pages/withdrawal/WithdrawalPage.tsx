import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router'
import { Alert, Field } from '../../components/Form'
import { api, ApiError, apiUrl, type FieldErrors } from '../../lib/api'
import type { WithdrawalInfo, WithdrawalResult } from '../../types/withdrawal'
import './withdrawal.css'
import { useConfirm } from '../../components/confirm'

const TRAINING_LOG_CSV_URL = apiUrl('/api/my/training_logs/export')

// 退会（本人, W2-W7）：退会すると起きること、メモの CSV のダウンロード、退会できない理由（返金審査中, W3）、
// パスワードの再入力と最終確認。退会するとすべての端末でログアウトされる。
// The server checks everything again (password, refund reviews); no refund or refund request is made.
export function WithdrawalPage() {
  const confirm = useConfirm()
  const navigate = useNavigate()
  const [info, setInfo] = useState<WithdrawalInfo | null>(null)
  const [loadError, setLoadError] = useState('')
  const [password, setPassword] = useState('')
  const [agreed, setAgreed] = useState(false)
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [sending, setSending] = useState(false)

  useEffect(() => {
    api
      .get<WithdrawalInfo>('/api/my/withdrawal')
      .then(setInfo)
      .catch((e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: '退会しますか？\nすべての端末でログアウトされ、ログインできなくなります。この操作は取り消せません。', confirmLabel: '退会する', danger: true }))) return
    setSending(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<WithdrawalResult>('/api/my/withdrawal', { password })
      // The completion page updates the login state after it opens (clearing it here would make this page,
      // which requires a login, redirect to /login before the navigation finishes).
      navigate('/withdrawal/complete', { replace: true, state: data })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('退会できませんでした。')
      window.scrollTo(0, 0)
    } finally {
      setSending(false)
    }
  }

  if (loadError) {
    return (
      <>
        <h1>退会</h1>
        <Alert kind="error">{loadError}</Alert>
        <Link to="/profile">← マイページ</Link>
      </>
    )
  }
  if (!info) return <p className="muted">読み込み中…</p>

  const retention = info.retention.label

  return (
    <>
      <p className="meta">
        <Link to="/profile">← マイページ</Link>
      </p>
      <h1>退会</h1>
      <Alert kind="error">{message}</Alert>

      <section className="card">
        <h2>退会する前に：トレーニングメモのダウンロード</h2>
        <p>
          退会すると、トレーニングメモは閲覧できなくなります。必要な場合は、先に CSV ファイル（Excel で開けます）でダウンロードしてください
          （現在 {info.training_logs_count}件）。
        </p>
        <a className="button secondary" href={TRAINING_LOG_CSV_URL} download>
          トレーニングメモを CSV でダウンロード
        </a>
      </section>

      <section className="card withdrawal-effects">
        <h2>退会すると起きること</h2>
        <ul>
          <li>
            <strong>ログインできなくなります。</strong>ログイン中のすべての端末でログアウトされ、購入したプログラムとトレーニングメモも閲覧できなくなります。
          </li>
          <li>
            <strong>販売中のプログラムは販売停止になります。</strong>検索・プログラムの詳細に表示されなくなります。
            {info.programs_to_suspend.length > 0 ? (
              <span className="withdrawal-program-list">
                対象：{info.programs_to_suspend.map((p) => `「${p.title}」`).join('')}（{info.programs_to_suspend.length}件）
              </span>
            ) : (
              <span className="muted">（現在、販売中のプログラムはありません）</span>
            )}
          </li>
          {info.admin_suspended_programs_count > 0 && (
            <li>運営により非公開・販売停止・公開終了になっているプログラム（{info.admin_suspended_programs_count}件）は、そのまま残ります。</li>
          )}
          <li>
            すでに購入した方は、購入時点の内容を引き続き閲覧・記録できます。販売者の名前は「退会したユーザー」と表示されます。
          </li>
          <li>投稿したレビューは残り、投稿者は「退会したユーザー」と表示されます（星の平均と件数にも含まれます）。</li>
          <li>
            プロフィールなどの個人情報とトレーニングメモは、退会から{retention}保存した後に削除します。
            保存期間中は、同じメールアドレスで新しく登録できません。
          </li>
          <li>
            デモ注文・返金などの取引の記録は、必要な範囲で保存します（詳しくは<Link to="/data-after-withdrawal">退会後のデータの扱い</Link>）。
          </li>
          <li>退会しても返金は行われず、返金申請も作られません。</li>
        </ul>
      </section>

      {!info.can_withdraw ? (
        <section className="card">
          <h2>現在は退会できません</h2>
          <Alert kind="error">
            {info.blockers.map((b) => (
              <p key={b}>{b}</p>
            ))}
          </Alert>
          <div className="button-row button-row-wrap">
            <Link className="button secondary" to="/purchases">
              購入履歴
            </Link>
            <Link className="button secondary" to="/sales/refunds">
              販売したプログラムの返金申請
            </Link>
          </div>
        </section>
      ) : (
        <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
          <h2>退会の手続き</h2>
          <Field
            label="パスワード（本人確認のため）"
            name="password"
            type="password"
            autoComplete="current-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            errors={errors}
          />
          <label className="withdrawal-agree">
            <input type="checkbox" checked={agreed} onChange={(e) => setAgreed(e.target.checked)} />
            <span>上記の「退会すると起きること」を確認しました</span>
          </label>
          <button type="submit" className="button danger-solid" disabled={sending || !agreed || !password}>
            {sending ? '処理中…' : '退会する'}
          </button>
          <Link className="form-footer" to="/profile">
            キャンセル
          </Link>
        </form>
      )}
    </>
  )
}
