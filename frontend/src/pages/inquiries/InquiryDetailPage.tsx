import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import {
  formatInquiryDateTime,
  formatYmd,
  INQUIRY_CATEGORY_LABELS,
  INQUIRY_REPLY_GUIDE,
  INQUIRY_STATUS_BADGE,
  INQUIRY_STATUS_LABELS,
  type InquiryDetail,
} from '../../types/inquiry'

type Loaded = { key: string; inquiry?: InquiryDetail; error?: string }

// 自分のお問い合わせ詳細：内容・送信日時・運営からの返信・対応状況・追加返信
// Message bodies are rendered as text (never as HTML).
export function InquiryDetailPage() {
  const { id = '' } = useParams()
  const location = useLocation()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState((location.state as { flash?: string } | null)?.flash ?? '')

  useEffect(() => {
    api
      .get<{ inquiry: InquiryDetail }>(`/api/my/inquiries/${id}`)
      .then((data) => setLoaded({ key, inquiry: data.inquiry }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const i = loaded?.inquiry
  if (!loaded || (!i && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!i) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/inquiries">お問い合わせ一覧へ</Link>
      </>
    )
  }

  const reload = (message: string) => {
    setFlash(message)
    setVersion((v) => v + 1)
  }

  return (
    <>
      <p className="meta">
        <Link to="/inquiries">← お問い合わせ一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={INQUIRY_STATUS_BADGE[i.status]}>{INQUIRY_STATUS_LABELS[i.status]}</span>
          <span>No.{i.id}</span>
          <span>{INQUIRY_CATEGORY_LABELS[i.category]}</span>
        </div>
        <h1 className="news-article-title">{i.subject}</h1>
        {i.status === 'in_progress' && i.expected_reply_on && (
          <p className="alert alert-info">回答予定日：{formatYmd(i.expected_reply_on)}（目安です）</p>
        )}
        <p className="hint">送信日時：{formatInquiryDateTime(i.created_at)}</p>
        {i.status !== 'resolved' && <p className="hint">{INQUIRY_REPLY_GUIDE}</p>}
      </section>

      <ol className="thread">
        {i.messages.map((m, index) => (
          <li key={m.id} className={m.from === 'admin' ? 'thread-item admin' : 'thread-item user'}>
            <div className="thread-head">
              <strong>
                {m.from === 'admin' ? '運営からの返信' : index === 0 ? 'あなたのお問い合わせ' : 'あなたの追加返信'}
              </strong>
              <time dateTime={m.created_at}>{formatInquiryDateTime(m.created_at)}</time>
            </div>
            <div className="thread-body">{m.body}</div>
          </li>
        ))}
      </ol>

      {!i.messages.some((m) => m.from === 'admin') && (
        <p className="muted">運営からの返信をお待ちください。返信があると登録メールアドレスにお知らせします。</p>
      )}

      <FollowUpForm inquiryId={i.id} resolved={i.status === 'resolved'} onDone={reload} />
    </>
  )
}

// Policy 4: the user can add a follow-up to the same inquiry (a resolved one goes back to 未対応).
function FollowUpForm({ inquiryId, resolved, onDone }: { inquiryId: number; resolved: boolean; onDone: (m: string) => void }) {
  const [body, setBody] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/my/inquiries/${inquiryId}/messages`, { body })
      setBody('')
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('送信できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form" onSubmit={handleSubmit} noValidate>
      <h2>追加で返信する</h2>
      {resolved && (
        <p className="hint">このお問い合わせは「対応済み」です。追加で返信すると「未対応」に戻り、運営が改めて確認します。</p>
      )}
      <Alert kind="error">{message}</Alert>
      <TextAreaField
        label="返信内容"
        name="body"
        rows={4}
        maxLength={5000}
        value={body}
        onChange={(e) => setBody(e.target.value)}
        errors={errors}
        hint="パスワードなどの秘密情報は書かないでください。"
      />
      <button type="submit" className="button" disabled={busy || !body.trim()}>
        {busy ? '送信中…' : '送信する'}
      </button>
    </form>
  )
}
