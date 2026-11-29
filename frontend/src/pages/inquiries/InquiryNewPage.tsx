import { useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router'
import { Alert, Field, SelectField, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { INQUIRY_CATEGORY_LABELS, INQUIRY_REPLY_GUIDE, type InquiryDetail } from '../../types/inquiry'

// お問い合わせ送信（仕様：問い合わせカテゴリーを選び、運営へ問い合わせる）
export function InquiryNewPage() {
  const navigate = useNavigate()
  const [form, setForm] = useState({ category: '', subject: '', body: '' })
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [submitting, setSubmitting] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setSubmitting(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ inquiry: InquiryDetail }>('/api/my/inquiries', { inquiry: form })
      navigate(`/inquiries/${data.inquiry.id}`, {
        state: { flash: 'お問い合わせを送信しました。受付の確認メールを登録メールアドレスに送信します。' },
      })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('送信できませんでした。')
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <>
      <p className="meta">
        <Link to="/inquiries">← お問い合わせ一覧</Link>
      </p>
      <h1>お問い合わせ</h1>
      <form className="card form" onSubmit={handleSubmit} noValidate>
        <p className="hint">{INQUIRY_REPLY_GUIDE}</p>
        <Alert kind="error">{message}</Alert>
        <SelectField
          label="お問い合わせの種類（必須）"
          name="category"
          value={form.category}
          onChange={(e) => setForm({ ...form, category: e.target.value })}
          errors={errors}
          placeholder="選択してください"
          options={Object.entries(INQUIRY_CATEGORY_LABELS).map(([value, label]) => ({ value, label }))}
        />
        <Field
          label="件名（必須）"
          name="subject"
          maxLength={100}
          value={form.subject}
          onChange={(e) => setForm({ ...form, subject: e.target.value })}
          errors={errors}
        />
        <TextAreaField
          label="お問い合わせ内容（必須）"
          name="body"
          rows={8}
          maxLength={5000}
          value={form.body}
          onChange={(e) => setForm({ ...form, body: e.target.value })}
          errors={errors}
          hint={`${form.body.length} / 5000文字。パスワードなどの秘密情報は書かないでください。`}
        />
        <button type="submit" className="button" disabled={submitting}>
          {submitting ? '送信中…' : '送信する'}
        </button>
      </form>
    </>
  )
}
