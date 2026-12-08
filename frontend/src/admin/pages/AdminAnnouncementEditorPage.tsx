import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router'
import { Alert, Field, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDateTime } from '../format'
import type { AdminAnnouncement } from '../types'

type Form = { title: string; body: string }
type Loaded = { id: string; form?: Form; announcement?: AdminAnnouncement; error?: string }

const TITLE_MAX = 100
const BODY_MAX = 10000

// お知らせの作成・編集・配信（N5-N7）。下書き保存 → 内容を確認して「配信する」（確認ダイアログ）。
// 配信後も編集でき、利用者には最新の内容と「更新：日時」が表示される（既読・未読は変わらない）。
export function AdminAnnouncementEditorPage() {
  const { id } = useParams()
  const isNew = id === undefined
  const navigate = useNavigate()
  const flash = (useLocation().state as { flash?: string } | null)?.flash
  const [version, setVersion] = useState(0)
  const [loaded, setLoaded] = useState<Loaded | null>(isNew ? { id: 'new', form: { title: '', body: '' } } : null)
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState<{ kind: 'success' | 'error'; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (isNew) return
    api
      .get<{ announcement: AdminAnnouncement }>(`/api/admin/announcements/${id}`)
      .then(({ announcement: a }) => setLoaded({ id: id!, announcement: a, form: { title: a.title, body: a.body ?? '' } }))
      .catch((e: unknown) => setLoaded({ id: id!, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, isNew, version])

  if (!loaded || (!isNew && loaded.id !== id)) return <p className="muted">読み込み中…</p>
  if (!loaded.form) return <Alert kind="error">{loaded.error}</Alert>

  const form = loaded.form
  const a = loaded.announcement
  const published = a?.status === 'published'
  const retracted = a?.status === 'retracted'
  const set = (key: keyof Form, value: string) => setLoaded({ ...loaded, form: { ...form, [key]: value } })

  const handleSave = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErrors({})
    setMessage(null)
    try {
      if (isNew) {
        const data = await api.post<{ message: string; announcement: AdminAnnouncement }>('/api/admin/announcements', form)
        navigate(`/admin/announcements/${data.announcement.id}`, { replace: true, state: { flash: data.message } })
      } else {
        const data = await api.patch<{ message: string; announcement: AdminAnnouncement }>(`/api/admin/announcements/${id}`, form)
        setMessage({ kind: 'success', text: data.message })
        setVersion((v) => v + 1)
      }
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage({ kind: 'error', text: err.message })
      } else setMessage({ kind: 'error', text: '保存できませんでした。' })
    } finally {
      setBusy(false)
    }
  }

  const handlePublish = async () => {
    if (!window.confirm(`「${a?.title}」を配信しますか？\n利用者全員の「通知」に表示されます。配信の取り消しはできません（配信後も編集はできます）。`)) return
    setBusy(true)
    setMessage(null)
    try {
      const data = await api.post<{ message: string }>(`/api/admin/announcements/${id}/publication`)
      navigate('/admin/announcements', { state: { flash: data.message } })
    } catch (err) {
      setMessage({ kind: 'error', text: err instanceof ApiError ? err.message : '配信できませんでした。' })
      setBusy(false)
    }
  }

  const changed = a ? form.title !== a.title || form.body !== (a.body ?? '') : false

  return (
    <>
      <p className="meta">
        <Link to="/admin/announcements">← お知らせ配信</Link>
      </p>
      <h1>
        {isNew ? 'お知らせの作成' : retracted ? 'お知らせ（配信取り消し済み）' : published ? 'お知らせの編集（配信済み）' : 'お知らせの編集（下書き）'}
      </h1>
      <Alert kind="success">{flash}</Alert>
      {message && <Alert kind={message.kind}>{message.text}</Alert>}
      {a && (
        <dl className="details card announcement-admin-meta">
          <dt>状態</dt>
          <dd>
            <span className={published ? 'badge ok' : retracted ? 'badge ng' : 'badge pending'}>{a.status_label}</span>
          </dd>
          {retracted && (
            <>
              <dt>配信を取り消した日時</dt>
              <dd>
                {a.retracted_at && formatDateTime(a.retracted_at)}（{a.retracted_by}）
              </dd>
              <dt>取り消しの理由</dt>
              <dd className="pre-wrap">{a.retraction_reason}</dd>
            </>
          )}
          <dt>配信日時</dt>
          <dd>{a.published_at ? formatDateTime(a.published_at) : <span className="muted">未配信</span>}</dd>
          <dt>最終更新</dt>
          <dd>
            {formatDateTime(a.updated_at)}（{a.updated_by}）
          </dd>
          {a.content_updated_at && (
            <>
              <dt>利用者に表示する更新日時</dt>
              <dd>{formatDateTime(a.content_updated_at)}</dd>
            </>
          )}
        </dl>
      )}
      {published && (
        <div className="alert alert-info">
          <p>配信済みです。保存した内容は利用者の通知にすぐ反映され、「更新：日時」が表示されます（既読・未読は変わりません）。</p>
        </div>
      )}

      {retracted && a ? (
        <section className="card">
          <p className="hint">配信を取り消したお知らせは、利用者の通知一覧に表示されません。編集・再配信はできません（もう一度出すときは新しく作成してください）。</p>
          <h2>{a.title}</h2>
          <div className="pre-wrap">{a.body}</div>
        </section>
      ) : (
      <form className="card form" onSubmit={handleSave} noValidate>
        <Field
          label="タイトル（必須）"
          name="title"
          maxLength={TITLE_MAX}
          value={form.title}
          onChange={(e) => set('title', e.target.value)}
          errors={errors}
          hint={`${form.title.length} / ${TITLE_MAX}文字`}
        />
        <TextAreaField
          label="本文（必須）"
          name="body"
          rows={10}
          maxLength={BODY_MAX}
          value={form.body}
          onChange={(e) => set('body', e.target.value)}
          errors={errors}
          hint={`改行はそのまま表示されます（HTMLやMarkdownは使えません）。${form.body.length} / ${BODY_MAX}文字`}
        />
        <div className="button-row button-row-wrap">
          <button type="submit" className={published ? 'button' : 'button secondary'} disabled={busy}>
            {busy ? '処理中…' : isNew || !published ? '下書き保存' : '保存する'}
          </button>
          {a && !published && (
            <button type="button" className="button" onClick={handlePublish} disabled={busy || changed}>
              配信する
            </button>
          )}
        </div>
        {a && !published && changed && <p className="hint">配信する前に、変更を下書き保存してください。</p>}
      </form>
      )}
      {published && a && <RetractForm announcement={a} />}
    </>
  )
}

// 配信取り消し（P7）：理由は必須・確認ダイアログ。取り消すと利用者全員の通知一覧から消え、未読の件数にも数えない。
function RetractForm({ announcement: a }: { announcement: AdminAnnouncement }) {
  const navigate = useNavigate()
  const [reason, setReason] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!window.confirm(`「${a.title}」の配信を取り消しますか？\n利用者全員の通知一覧から消えます。取り消したお知らせは編集・再配信できません。`)) return
    setBusy(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.delete<{ message: string }>(`/api/admin/announcements/${a.id}/publication`, { reason })
      navigate('/admin/announcements', { state: { flash: data.message } })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('取り消せませんでした。')
      setBusy(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>配信を取り消す</h2>
      <Alert kind="error">{message}</Alert>
      <TextAreaField
        label="取り消しの理由（必須）"
        name="reason"
        rows={3}
        maxLength={1000}
        value={reason}
        onChange={(e) => setReason(e.target.value)}
        errors={errors}
        hint="運営画面と操作履歴に記録されます（利用者には表示されません）。"
      />
      <button type="submit" className="button danger-solid" disabled={busy || !reason.trim()}>
        {busy ? '処理中…' : '配信を取り消す'}
      </button>
    </form>
  )
}
