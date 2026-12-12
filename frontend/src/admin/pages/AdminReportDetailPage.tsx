import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { REPORT_STATUS_BADGE, REPORT_STATUS_LABELS, type ReportStatus } from '../../types/report'
import { formatDateTime } from '../format'
import type { AdminReportDetail } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; report?: AdminReportDetail; error?: string }

// 通報の詳細：通報の内容・通報時点の対象の内容・今の対象の状態・ほかの通報・履歴と、対応状況の変更（R6）。
// The detail view and changes are recorded in the operator action log. Sanctions are done on the linked screens.
export function AdminReportDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ report: AdminReportDetail }>(`/api/admin/reports/${id}`)
      .then((data) => setLoaded({ key, report: data.report }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const r = loaded?.report
  if (!loaded || (!r && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!r) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/reports">通報一覧へ</Link>
      </>
    )
  }

  const s = r.snapshot
  const user = (u: AdminReportDetail['reporter']) => (
    <>
      <Link to={`/admin/users/${u.id}`}>{u.nickname ?? '（ニックネーム未設定）'}</Link> #{u.id}
      {u.suspended && <span className="badge ng">停止中</span>}
      {u.email_address && <div className="muted">{u.email_address}</div>}
    </>
  )

  return (
    <>
      <p className="meta">
        <Link to="/admin/reports">← 通報一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={REPORT_STATUS_BADGE[r.status]}>{r.status_label}</span>
          <span>No.{r.id}</span>
          <span>{r.target_kind_label}{r.context_label && `（${r.context_label}）`}</span>
        </div>
        <h1 className="news-article-title break">{r.reason_label}</h1>
        <p className="pre-wrap break">{r.detail}</p>
        {r.source_url && (
          <p className="break">
            転載先：<a href={r.source_url} target="_blank" rel="noopener noreferrer nofollow">{r.source_url}</a>
          </p>
        )}
        <p className="hint">通報日時 {formatDateTime(r.created_at)}</p>
      </section>

      <div className="admin-columns">
        <section className="card">
          <h2>通報時点の対象の内容</h2>
          <dl className="details">
            {r.target_kind === 'program' && (
              <>
                <dt>プログラム名</dt>
                <dd className="break">{s.title}</dd>
                <dt>販売者</dt>
                <dd>{s.seller_nickname ?? '（未設定）'}</dd>
                <dt>価格</dt>
                <dd>{s.price != null ? `${Number(s.price).toLocaleString('ja-JP')}円` : '—'}</dd>
                <dt>内容</dt>
                <dd className="pre-wrap break">{s.description ?? '—'}</dd>
              </>
            )}
            {r.target_kind === 'review' && (
              <>
                <dt>プログラム</dt>
                <dd className="break">{s.program_title}</dd>
                <dt>投稿者</dt>
                <dd>{s.author_nickname ?? '（未設定）'}</dd>
                <dt>星</dt>
                <dd>{s.rating} / 5{s.edited ? '（編集済み）' : ''}</dd>
                <dt>本文</dt>
                <dd className="pre-wrap break">{s.body}</dd>
              </>
            )}
            {r.target_kind === 'user' && (
              <>
                <dt>ニックネーム</dt>
                <dd>{s.nickname ?? '（未設定）'}</dd>
                <dt>手がかり</dt>
                <dd className="break">{s.clue}</dd>
                <dt>自己紹介</dt>
                <dd className="pre-wrap break">{s.bio ?? '—'}</dd>
              </>
            )}
          </dl>
          <p className="hint">通報後に対象が編集・削除されても、この内容は変わりません。</p>
        </section>

        <section className="card">
          <h2>今の状態と関係者</h2>
          <dl className="details">
            <dt>対象の今の状態</dt>
            <dd>{r.current_state.label}</dd>
            <dt>通報されたユーザー</dt>
            <dd className="break">{user(r.reported_user)}</dd>
            <dt>通報者</dt>
            <dd className="break">{user(r.reporter)}</dd>
            <dt>同じ対象への通報</dt>
            <dd>
              ほかに{r.other_reports.total}件（未対応・対応中 {r.other_reports.active}件）
            </dd>
          </dl>
          {!r.personal_info_visible && <p className="hint">個人情報の閲覧権限がないため、メールアドレスは表示されません。</p>}
          <h3 className="sub-heading">処分する場合（各画面で行います）</h3>
          <div className="button-row admin-link-row">
            {r.review_id && r.target_kind === 'review' && (
              <Link className="button secondary small" to={`/admin/reviews/${r.review_id}`}>
                レビュー管理で開く
              </Link>
            )}
            {r.program_id && r.target_kind !== 'user' && (
              <Link className="button secondary small" to={`/admin/programs/${r.program_id}`}>
                商品管理で開く
              </Link>
            )}
            <Link className="button secondary small" to={`/admin/users/${r.reported_user.id}`}>
              ユーザー詳細で開く
            </Link>
          </div>
        </section>
      </div>

      {r.next_statuses.length > 0 ? (
        <StatusForm report={r} onDone={(m) => { setFlash(m); setVersion((v) => v + 1) }} />
      ) : (
        <section className="card">
          <p className="muted">対応を終えた通報です。対応状況は変更できません。</p>
        </section>
      )}

      <section className="card">
        <h2>対応の履歴</h2>
        {r.history.length === 0 ? (
          <p className="muted">まだ対応の記録はありません。</p>
        ) : (
          <ul className="history">
            {r.history.map((h, i) => (
              <li key={i}>
                {formatDateTime(h.created_at)} {REPORT_STATUS_LABELS[h.from]} → {REPORT_STATUS_LABELS[h.to]} <span className="muted">（{h.admin}）</span>
                {h.note && <div className="pre-wrap break">メモ：{h.note}</div>}
              </li>
            ))}
          </ul>
        )}
      </section>
    </>
  )
}

function StatusForm({ report: r, onDone }: { report: AdminReportDetail; onDone: (message: string) => void }) {
  const confirm = useConfirm()
  const [to, setTo] = useState<ReportStatus>(r.next_statuses[0])
  const [note, setNote] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [sending, setSending] = useState(false)
  const noteRequired = to === 'resolved' || to === 'no_action'

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    if (noteRequired && !note.trim()) {
      setFieldErrors({ note: ['対応内容のメモを入力してください'] })
      return
    }
    setFieldErrors({})
    if (!(await confirm({ message: `対応状況を「${REPORT_STATUS_LABELS[to]}」に変更しますか？`, confirmLabel: '変更する' }))) return
    setSending(true)
    try {
      const data = await api.patch<{ message: string }>(`/api/admin/reports/${r.id}`, { status: to, note })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('変更に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <form className="card form" onSubmit={handleSubmit} noValidate>
      <h2>対応状況を変更する</h2>
      <Alert kind="error">{error}</Alert>
      <fieldset className="fieldset">
        <legend>変更後の状況</legend>
        {r.next_statuses.map((s) => (
          <label key={s} className="radio-line">
            <input type="radio" name="report-status" value={s} checked={to === s} onChange={() => setTo(s)} />
            {REPORT_STATUS_LABELS[s]}
          </label>
        ))}
      </fieldset>
      <TextAreaField
        label={noteRequired ? '対応内容のメモ（必須・運営内部）' : '対応内容のメモ（任意・運営内部）'}
        name="note"
        rows={3}
        maxLength={1000}
        value={note}
        onChange={(e) => setNote(e.target.value)}
        errors={fieldErrors}
        hint="通報者には表示されません。通報者の画面は「受付済み／対応中／対応を終えました」だけです。"
      />
      <button type="submit" className="button" disabled={sending}>
        {sending ? '処理中…' : '変更する'}
      </button>
    </form>
  )
}
