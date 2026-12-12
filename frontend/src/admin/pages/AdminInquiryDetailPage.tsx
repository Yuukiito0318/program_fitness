import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, Field, SelectField, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import {
  INQUIRY_CATEGORY_LABELS,
  INQUIRY_STATUS_BADGE,
  INQUIRY_STATUS_LABELS,
  type InquiryStatus,
} from '../../types/inquiry'
import { formatDateTime } from '../format'
import type { AdminInquiryDetail } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; inquiry?: AdminInquiryDetail; error?: string }
type Operator = { id: number; name: string }

const statusOptions = Object.entries(INQUIRY_STATUS_LABELS).map(([value, label]) => ({ value, label }))

// 問い合わせ詳細（仕様：内容・過去のやりとりを確認し、返信する。担当者・内部メモ・対応状況を記録する）
// The detail view is recorded in the operator action log. Message bodies are shown as text.
export function AdminInquiryDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [operators, setOperators] = useState<Operator[]>([])
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ inquiry: AdminInquiryDetail }>(`/api/admin/inquiries/${id}`)
      .then((data) => setLoaded({ key, inquiry: data.inquiry }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  useEffect(() => {
    api
      .get<{ operators: Operator[] }>('/api/admin/operators')
      .then((data) => setOperators(data.operators))
      .catch(() => setOperators([]))
  }, [])

  const reload = (message: string) => {
    setFlash(message)
    setVersion((v) => v + 1)
  }

  const i = loaded?.inquiry
  if (!loaded || (!i && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!i) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/inquiries">お問い合わせ一覧へ</Link>
      </>
    )
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin/inquiries">← お問い合わせ一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={INQUIRY_STATUS_BADGE[i.status]}>{INQUIRY_STATUS_LABELS[i.status]}</span>
          <span>No.{i.id}</span>
          <span>{INQUIRY_CATEGORY_LABELS[i.category]}</span>
        </div>
        <h1 className="news-article-title">{i.subject}</h1>
        <dl className="details">
          <dt>受付方法</dt>
          <dd>{i.source === 'guest' ? 'ログイン不要のお問い合わせフォーム' : '会員（ログイン中に送信）'}</dd>
          {i.source === 'guest' ? (
            <>
              <dt>お名前</dt>
              <dd className="break">{i.contact_name ?? <span className="muted">（未入力）</span>}</dd>
              <dt>連絡先</dt>
              <dd className="break">
                {i.personal_info_visible ? (
                  i.contact_email
                ) : (
                  <span className="muted">個人情報の閲覧権限がないため表示されません（返信はこのアドレスに送られます）</span>
                )}
              </dd>
              <dt>登録ユーザー</dt>
              <dd className="break">
                {i.matched_user ? (
                  <>
                    連絡先と同じメールアドレスの登録ユーザー：
                    <Link to={`/admin/users/${i.matched_user.id}`}>{i.matched_user.nickname ?? '（ニックネーム未設定）'}</Link> #
                    {i.matched_user.id}
                    {i.matched_user.suspended && <span className="badge ng">停止中</span>}
                    <div className="hint">本人とは限りません。この情報は利用者には表示されません。</div>
                  </>
                ) : (
                  <span className="muted">一致する登録ユーザーなし</span>
                )}
              </dd>
            </>
          ) : (
            i.user && (
              <>
                <dt>利用者</dt>
                <dd className="break">
                  <Link to={`/admin/users/${i.user.id}`}>{i.user.nickname ?? '（ニックネーム未設定）'}</Link> #{i.user.id}
                  {i.user.email_address && <div className="muted">{i.user.email_address}</div>}
                  {i.user.suspended && <span className="badge ng">停止中</span>}
                </dd>
              </>
            )
          )}
          <dt>受信日時</dt>
          <dd>{formatDateTime(i.created_at)}</dd>
          <dt>担当者</dt>
          <dd>{i.assigned_admin?.name ?? <span className="muted">未設定</span>}</dd>
          <dt>回答予定日</dt>
          <dd>{i.expected_reply_on ?? <span className="muted">未設定</span>}</dd>
        </dl>
      </section>

      <h2 className="section-heading">やりとり</h2>
      <ol className="thread">
        {i.messages.map((m, index) => (
          <li key={m.id} className={m.from === 'admin' ? 'thread-item admin' : 'thread-item user'}>
            <div className="thread-head">
              <strong>
                {m.from === 'admin' ? `運営からの返信（${m.admin_name}）` : index === 0 ? '利用者のお問い合わせ' : '利用者からの追加返信'}
              </strong>
              <time dateTime={m.created_at}>{formatDateTime(m.created_at)}</time>
            </div>
            <div className="thread-body">{m.body}</div>
          </li>
        ))}
      </ol>

      <ReplyForm inquiryId={i.id} currentStatus={i.status} guest={i.source === 'guest'} onDone={reload} />
      <StatusForm inquiry={i} operators={operators} onDone={reload} />

      <section className="card internal">
        <h2>運営内部メモ</h2>
        <p className="hint">運営画面にだけ表示されます。利用者の画面や通知メールには表示されません。</p>
        {i.notes.length === 0 ? (
          <p className="muted">内部メモはありません。</p>
        ) : (
          <ul className="history">
            {i.notes.map((n) => (
              <li key={n.id}>
                <div className="muted">
                  {formatDateTime(n.created_at)}（{n.admin_name}）
                </div>
                <div className="thread-body">{n.body}</div>
              </li>
            ))}
          </ul>
        )}
        <NoteForm inquiryId={i.id} onDone={reload} />
      </section>

      <section className="card">
        <h2>履歴</h2>
        <ul className="history">
          {i.events.map((e) => (
            <li key={e.id}>
              <span className="muted">{formatDateTime(e.created_at)}</span> {e.action_label}（{e.actor}）
              {describeEvent(e)}
            </li>
          ))}
        </ul>
      </section>
    </>
  )
}

function describeEvent(e: AdminInquiryDetail['events'][number]): string {
  const d = e.data as { from?: InquiryStatus; to?: string; expected_reply_on?: string | null }
  if (e.action === 'status_changed' && d.from && d.to) {
    const to = INQUIRY_STATUS_LABELS[d.to as InquiryStatus] ?? d.to
    return `：${INQUIRY_STATUS_LABELS[d.from]} → ${to}${d.expected_reply_on ? `（回答予定日 ${d.expected_reply_on}）` : ''}`
  }
  if (e.action === 'assigned') return `：${d.to ?? '未設定'}`
  return ''
}

function ReplyForm({ inquiryId, currentStatus, guest, onDone }: { inquiryId: number; currentStatus: InquiryStatus; guest: boolean; onDone: (m: string) => void }) {
  const confirm = useConfirm()
  const [body, setBody] = useState('')
  const [status, setStatus] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!(await confirm({ message: 'この内容で返信しますか？利用者の画面に表示され、メールでも通知されます。', confirmLabel: '返信する' }))) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string }>(`/api/admin/inquiries/${inquiryId}/replies`, {
        body,
        status: status || undefined,
      })
      setBody('')
      setStatus('')
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('返信できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form" onSubmit={handleSubmit} noValidate>
      <h2>返信する</h2>
      <Alert kind="error">{message}</Alert>
      <TextAreaField
        label={guest ? '返信内容（連絡先メールアドレスに送信されます）' : '返信内容（利用者に表示され、メールで通知されます）'}
        name="body"
        rows={6}
        maxLength={5000}
        value={body}
        onChange={(e) => setBody(e.target.value)}
        errors={errors}
        hint="内部向けの内容は書かず、下の「運営内部メモ」に記録してください。"
      />
      <SelectField
        label="返信と同時に対応状況を変更（任意）"
        name="status"
        value={status}
        onChange={(e) => setStatus(e.target.value)}
        errors={errors}
        placeholder={`変更しない（現在：${INQUIRY_STATUS_LABELS[currentStatus]}）`}
        options={statusOptions}
      />
      <button type="submit" className="button" disabled={busy || !body.trim()}>
        {busy ? '送信中…' : '返信する'}
      </button>
    </form>
  )
}

function StatusForm({ inquiry, operators, onDone }: { inquiry: AdminInquiryDetail; operators: Operator[]; onDone: (m: string) => void }) {
  const [status, setStatus] = useState<string>(inquiry.status)
  const [assignee, setAssignee] = useState(inquiry.assigned_admin?.id.toString() ?? '')
  const [expected, setExpected] = useState(inquiry.expected_reply_on ?? '')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.patch<{ message: string }>(`/api/admin/inquiries/${inquiry.id}`, {
        status,
        assigned_admin_id: assignee || null,
        expected_reply_on: status === 'in_progress' ? expected || null : null,
      })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('更新できませんでした。')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="card form" onSubmit={handleSubmit} noValidate>
      <h2>対応状況・担当者</h2>
      <Alert kind="error">{message}</Alert>
      <div className="field-row">
        <SelectField label="対応状況" name="status" value={status} onChange={(e) => setStatus(e.target.value)}
          errors={errors} options={statusOptions} />
        <SelectField
          label="担当者"
          name="assigned_admin_id"
          value={assignee}
          onChange={(e) => setAssignee(e.target.value)}
          errors={errors}
          placeholder="未設定"
          options={operators.map((o) => ({ value: String(o.id), label: o.name }))}
        />
      </div>
      {status === 'in_progress' && (
        <Field
          label="回答予定日（任意・設定や変更をすると利用者にメールで通知されます）"
          name="expected_reply_on"
          type="date"
          value={expected}
          onChange={(e) => setExpected(e.target.value)}
          errors={errors}
        />
      )}
      <button type="submit" className="button secondary" disabled={busy}>
        {busy ? '更新中…' : '更新する'}
      </button>
    </form>
  )
}

function NoteForm({ inquiryId, onDone }: { inquiryId: number; onDone: (m: string) => void }) {
  const [body, setBody] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    try {
      const data = await api.post<{ message: string }>(`/api/admin/inquiries/${inquiryId}/notes`, { body })
      setBody('')
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) setErrors({ body: [err.message], ...err.fieldErrors })
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form" onSubmit={handleSubmit} noValidate>
      <TextAreaField label="内部メモを追加" name="body" rows={3} maxLength={2000} value={body}
        onChange={(e) => setBody(e.target.value)} errors={errors} />
      <button type="submit" className="button secondary small" disabled={busy || !body.trim()}>
        {busy ? '追加中…' : 'メモを追加'}
      </button>
    </form>
  )
}
