import { useState, type FormEvent } from 'react'
import { useAuth } from '../auth/AuthContext'
import { api, ApiError, type FieldErrors } from '../lib/api'
import { REPORT_DETAIL_MAX, REPORT_REASONS, type ReportReason, type ReportTarget } from '../types/report'
import { FieldMessages } from './Form'
import './report.css'

type Props = {
  target: ReportTarget
  /** Button text, e.g. "このプログラムを通報する" */
  label: string
  /** Pre-selected reason (e.g. copyright from the purchased-program view) */
  defaultReason?: ReportReason
}

// 「通報する」ボタンと入力欄（ログイン中だけ表示。R1）。The server decides whether the target can be reported;
// the reported person is never told who reported.
export function ReportButton({ target, label, defaultReason }: Props) {
  const { user } = useAuth()
  const [open, setOpen] = useState(false)
  const [reason, setReason] = useState<ReportReason | ''>(defaultReason ?? '')
  const [detail, setDetail] = useState('')
  const [url, setUrl] = useState('')
  const [errors, setErrors] = useState<FieldErrors>({})
  const [error, setError] = useState('')
  const [done, setDone] = useState('')
  const [sending, setSending] = useState(false)

  if (!user) return null

  const tooLong = detail.length > REPORT_DETAIL_MAX
  const formId = `report-${target.target_kind}-${'program_id' in target ? target.program_id : target.review_id}-${'context' in target ? target.context : 'self'}`

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    const found: FieldErrors = {}
    if (!reason) found.reason_category = ['理由の種類を選んでください']
    if (!detail.trim()) found.detail = ['詳細を入力してください']
    else if (tooLong) found.detail = [`詳細は${REPORT_DETAIL_MAX}文字以内で入力してください`]
    setErrors(found)
    if (Object.keys(found).length > 0) return
    setSending(true)
    try {
      const data = await api.post<{ message: string }>('/api/my/reports', {
        report: { ...target, reason_category: reason, detail, source_url: reason === 'copyright' && url.trim() ? url.trim() : undefined },
      })
      setDone(data.message)
      setOpen(false)
      setDetail('')
      setUrl('')
    } catch (err) {
      if (err instanceof ApiError) {
        if (err.payload.code === 'already_reported') {
          setDone(err.message)
          setOpen(false)
        } else {
          setError(err.message)
          setErrors(err.fieldErrors)
        }
      } else setError('送信に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="report">
      {done && (
        <p className="report-done" role="status">
          {done}
        </p>
      )}
      {!open && !done && (
        <button type="button" className="report-toggle" aria-expanded={false} aria-controls={formId} onClick={() => setOpen(true)}>
          ⚑ {label}
        </button>
      )}
      {open && (
        <form id={formId} className="report-form" onSubmit={handleSubmit} noValidate>
          <p className="report-form-title">{label}</p>
          <p className="hint">運営が確認します。通報したことは相手に知らされません。</p>
          {error && <p className="error">{error}</p>}
          <div className="field">
            <label htmlFor={`${formId}-reason`}>理由の種類（必須）</label>
            <select id={`${formId}-reason`} value={reason} onChange={(e) => setReason(e.target.value as ReportReason | '')}
              aria-invalid={(errors.reason_category ?? []).length > 0}>
              <option value="">選んでください</option>
              {Object.entries(REPORT_REASONS).map(([value, text]) => (
                <option key={value} value={value}>
                  {text}
                </option>
              ))}
            </select>
            <FieldMessages messages={errors.reason_category ?? []} />
          </div>
          <div className="field">
            <label htmlFor={`${formId}-detail`}>詳細（必須）</label>
            <textarea id={`${formId}-detail`} rows={4} value={detail} onChange={(e) => setDetail(e.target.value)}
              aria-invalid={(errors.detail ?? []).length > 0 || tooLong} />
            <p className={tooLong ? 'hint error' : 'hint'}>
              {tooLong ? `${detail.length - REPORT_DETAIL_MAX}文字オーバーしています` : `残り${REPORT_DETAIL_MAX - detail.length}文字`}
            </p>
            <FieldMessages messages={errors.detail ?? []} />
          </div>
          {reason === 'copyright' && (
            <div className="field">
              <label htmlFor={`${formId}-url`}>転載先の URL（任意）</label>
              <input id={`${formId}-url`} type="url" inputMode="url" placeholder="https://" value={url} onChange={(e) => setUrl(e.target.value)}
                aria-invalid={(errors.source_url ?? []).length > 0} />
              <FieldMessages messages={errors.source_url ?? []} />
            </div>
          )}
          <div className="button-row">
            <button type="button" className="button secondary" onClick={() => setOpen(false)} disabled={sending}>
              キャンセル
            </button>
            <button type="submit" className="button" disabled={sending || tooLong}>
              {sending ? '送信中…' : '通報する'}
            </button>
          </div>
        </form>
      )}
    </div>
  )
}
