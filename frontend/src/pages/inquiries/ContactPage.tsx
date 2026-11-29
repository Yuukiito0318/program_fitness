import { useState, type FormEvent } from 'react'
import { Link } from 'react-router'
import { useAuth } from '../../auth/AuthContext'
import { Alert, Field, SelectField, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { INQUIRY_CATEGORY_LABELS, INQUIRY_REPLY_GUIDE } from '../../types/inquiry'

// ログインせずに使えるお問い合わせ窓口（policy 8：アカウント停止中などでログインできない人向け）。
// The result message is always the same, so nothing about accounts (existence, suspension) is revealed.
export function ContactPage() {
  const { user } = useAuth()
  const [form, setForm] = useState({ contact_email: '', contact_name: '', category: '', subject: '', body: '' })
  const [errors, setErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [done, setDone] = useState<{ message: string; number: number } | null>(null)
  const [submitting, setSubmitting] = useState(false)

  const set = (key: keyof typeof form, value: string) => setForm({ ...form, [key]: value })

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setSubmitting(true)
    setErrors({})
    setMessage('')
    try {
      const data = await api.post<{ message: string; reception_number: number }>('/api/contact', { contact: form })
      setDone({ message: data.message, number: data.reception_number })
    } catch (err) {
      if (err instanceof ApiError) {
        setErrors(err.fieldErrors)
        setMessage(err.message)
      } else setMessage('送信できませんでした。')
    } finally {
      setSubmitting(false)
    }
  }

  if (done) {
    return (
      <>
        <h1>お問い合わせ</h1>
        <section className="card">
          <Alert kind="success">{done.message}</Alert>
          <p>受付番号：No.{done.number}</p>
          <p className="hint">メールが届かない場合は、入力したメールアドレスに誤りがないか、迷惑メールフォルダをご確認ください。</p>
          <Link className="button secondary" to="/">
            ホームへ
          </Link>
        </section>
      </>
    )
  }

  return (
    <>
      <h1>お問い合わせ（ログインできない方）</h1>
      {user && (
        <div className="alert alert-info">
          <p>
            ログイン中です。<Link to="/inquiries/new">会員向けのお問い合わせフォーム</Link>
            を使うと、対応状況や返信を画面で確認できます。
          </p>
        </div>
      )}
      <form className="card form" onSubmit={handleSubmit} noValidate>
        <p>ログインできない場合（アカウント停止中、パスワードが分からないなど）は、こちらからお問い合わせください。</p>
        <p className="hint">
          {INQUIRY_REPLY_GUIDE}運営からの回答は、入力したメールアドレス宛にお送りします。
          パスワードを忘れた場合は、先に<Link to="/forgot-password">パスワード再設定</Link>をお試しください。
        </p>
        <Alert kind="error">{message}</Alert>
        <Field
          label="連絡先メールアドレス（必須）"
          name="contact_email"
          type="email"
          autoComplete="email"
          value={form.contact_email}
          onChange={(e) => set('contact_email', e.target.value)}
          errors={errors}
          hint="登録しているメールアドレスを入力すると、運営が確認しやすくなります。"
        />
        <Field
          label="お名前・ニックネーム（任意）"
          name="contact_name"
          maxLength={50}
          value={form.contact_name}
          onChange={(e) => set('contact_name', e.target.value)}
          errors={errors}
        />
        <SelectField
          label="お問い合わせの種類（必須）"
          name="category"
          value={form.category}
          onChange={(e) => set('category', e.target.value)}
          errors={errors}
          placeholder="選択してください"
          options={Object.entries(INQUIRY_CATEGORY_LABELS).map(([value, label]) => ({ value, label }))}
        />
        <Field
          label="件名（必須）"
          name="subject"
          maxLength={100}
          value={form.subject}
          onChange={(e) => set('subject', e.target.value)}
          errors={errors}
        />
        <TextAreaField
          label="お問い合わせ内容（必須）"
          name="body"
          rows={8}
          maxLength={5000}
          value={form.body}
          onChange={(e) => set('body', e.target.value)}
          errors={errors}
          hint="パスワードなどの秘密情報は書かないでください。"
        />
        <button type="submit" className="button" disabled={submitting}>
          {submitting ? '送信中…' : '送信する'}
        </button>
      </form>
    </>
  )
}
