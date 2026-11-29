import { useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router'
import { Alert, Field, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { REFUND_TEXT_MAX_LENGTH } from '../../types/refund'
import { useAdminAuth } from '../auth/AdminAuthContext'
import type { AdminRefundDetail } from '../types'

// 72時間経過後の例外申請の登録（悪質な取引など、運営が個別に判断する場合。例外理由は必須）。
// Requires the refund decision permission (also checked by the API).
export function AdminRefundExceptionPage() {
  const { admin } = useAdminAuth()
  const navigate = useNavigate()
  const [form, setForm] = useState({ order_number: '', reason: '', exception_reason: '' })
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [sending, setSending] = useState(false)

  if (!admin?.refund_decision_access) {
    return (
      <>
        <h1>例外申請の登録</h1>
        <Alert kind="error">返金申請を判断する権限がないため、例外申請を登録できません。</Alert>
      </>
    )
  }

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    const errors: FieldErrors = {}
    if (!form.order_number.trim()) errors.order_number = ['注文番号を入力してください']
    if (!form.reason.trim()) errors.reason = ['返金理由を入力してください']
    if (!form.exception_reason.trim()) errors.exception_reason = ['例外として受け付ける理由を入力してください']
    setFieldErrors(errors)
    if (Object.keys(errors).length > 0) return
    setSending(true)
    try {
      const data = await api.post<{ refund_request: AdminRefundDetail }>('/api/admin/refund_requests', form)
      navigate(`/admin/refunds/${data.refund_request.id}`)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('送信に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <>
      <p className="meta">
        <Link to="/admin/refunds">← 返金審査一覧</Link>
      </p>
      <h1>72時間経過後の例外申請の登録</h1>
      <p className="hint">デモのため実際の返金は行われません（申請の状態だけを記録します）。</p>
      <p className="hint">
        購入完了から72時間を過ぎた返金は原則受け付けません。悪質な取引など特別な事情がある場合に限り、運営が例外として申請を登録し、個別に審査します。
        登録後は通常の申請と同じく、販売者の意見・対応申請（登録から120時間）を経て最終判断します。登録者・日時・例外理由は記録されます。
      </p>
      <form className="card form" onSubmit={handleSubmit} noValidate>
        <Alert kind="error">{error}</Alert>
        <Field label="注文番号（必須）" name="order_number" placeholder="DEMO-YYYYMMDD-XXXXXX" maxLength={40}
          value={form.order_number} onChange={(e) => setForm({ ...form, order_number: e.target.value })} errors={fieldErrors} />
        <TextAreaField label="返金理由（必須・購入者からの申し出内容）" name="reason" rows={4} maxLength={REFUND_TEXT_MAX_LENGTH}
          value={form.reason} onChange={(e) => setForm({ ...form, reason: e.target.value })} errors={fieldErrors}
          hint={`${form.reason.length} / ${REFUND_TEXT_MAX_LENGTH}文字。販売者にも表示されます。`} />
        <TextAreaField label="例外として受け付ける理由（必須・運営内部）" name="exception_reason" rows={4} maxLength={REFUND_TEXT_MAX_LENGTH}
          value={form.exception_reason} onChange={(e) => setForm({ ...form, exception_reason: e.target.value })} errors={fieldErrors}
          hint={`${form.exception_reason.length} / ${REFUND_TEXT_MAX_LENGTH}文字`} />
        <button type="submit" className="button" disabled={sending}>
          {sending ? '登録中…' : '例外申請を登録する'}
        </button>
      </form>
    </>
  )
}
