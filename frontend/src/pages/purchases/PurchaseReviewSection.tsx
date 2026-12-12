import { useEffect, useState, type FormEvent } from 'react'
import { useLocation } from 'react-router'
import { Alert, FieldMessages } from '../../components/Form'
import { StarDisplay, StarInput } from '../../components/Stars'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDateTime } from '../../types/program'
import { formatMonthDay, REVIEW_BODY_MAX, type ReviewState } from '../../types/review'
import { useConfirm } from '../../components/confirm'

// レビュー（購入者）: post / edit / delete own review for one demo order. All conditions are checked by the server;
// this component only shows the reason (e.g. "11月11日から投稿できます").
export function PurchaseReviewSection({ purchaseId }: { purchaseId: number }) {
  const confirm = useConfirm()
  const [state, setState] = useState<ReviewState | null>(null)
  const [loadError, setLoadError] = useState('')
  const [editing, setEditing] = useState(false)
  const [rating, setRating] = useState<number | null>(null)
  const [body, setBody] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [sending, setSending] = useState(false)
  const path = `/api/my/purchases/${purchaseId}/review`

  useEffect(() => {
    api
      .get<{ review_state: ReviewState }>(path)
      .then((d) => setState(d.review_state))
      .catch((e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [path])

  // Links from the purchase history open "/purchases/:id#review": scroll once the section has rendered.
  const { hash } = useLocation()
  const loaded = state !== null
  useEffect(() => {
    if (loaded && hash === '#review') document.getElementById('review')?.scrollIntoView({ block: 'start' })
  }, [loaded, hash])

  if (loadError) return <Alert kind="error">{loadError}</Alert>
  if (!state) return null

  const review = state.review
  const formOpen = editing || (state.can_post && !review)
  const tooLong = body.length > REVIEW_BODY_MAX

  const startEdit = () => {
    setRating(review?.rating ?? null)
    setBody(review?.body ?? '')
    setFieldErrors({})
    setError('')
    setMessage('')
    setEditing(true)
  }

  const apply = (next: ReviewState, msg: string) => {
    setState(next)
    setMessage(msg)
    setEditing(false)
    setRating(null)
    setBody('')
  }

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    const errors: FieldErrors = {}
    if (!rating) errors.rating = ['星の評価を選んでください']
    if (!body.trim()) errors.body = ['レビュー本文を入力してください']
    else if (tooLong) errors.body = [`レビュー本文は${REVIEW_BODY_MAX}文字以内で入力してください`]
    setFieldErrors(errors)
    if (Object.keys(errors).length > 0) return
    setSending(true)
    try {
      const payload = { review: { rating, body } }
      const data = review
        ? await api.patch<{ message: string; review_state: ReviewState }>(path, payload)
        : await api.post<{ message: string; review_state: ReviewState }>(path, payload)
      apply(data.review_state, data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('送信に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  const handleDelete = async () => {
    if (!(await confirm({ message: 'レビューを削除しますか？\n削除したあと、同じ注文で新しく投稿し直すことはできます。', confirmLabel: '削除する', danger: true }))) return
    setSending(true)
    try {
      const data = await api.delete<{ message: string; review_state: ReviewState }>(path)
      apply(data.review_state, data.message)
    } catch (err) {
      setError(err instanceof ApiError ? err.message : '削除に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <section className="card" id="review">
      <h2>レビュー</h2>
      <Alert kind="success">{message}</Alert>
      <Alert kind="error">{error}</Alert>

      {review && !editing && (
        <div className="review-item own-review">
          <div className="review-item-head">
            <StarDisplay rating={review.rating} />
            <span className="muted">{formatDateTime(review.created_at)} 投稿</span>
            {review.edited && review.edited_at && <span className="muted">（編集済み：{formatDateTime(review.edited_at)}）</span>}
          </div>
          <p className="review-item-body">{review.body}</p>
          {review.status === 'hidden_refunded' && <p className="hint">返金が完了したため、このレビューは公開されていません。</p>}
          {state.edit_blocked_message && <p className="hint">{state.edit_blocked_message}</p>}
          <div className="button-row">
            {state.can_edit && (
              <button type="button" className="button secondary small" onClick={startEdit} disabled={sending}>
                編集する
              </button>
            )}
            {state.can_delete && (
              <button type="button" className="button small danger-outline" onClick={handleDelete} disabled={sending}>
                削除する
              </button>
            )}
          </div>
        </div>
      )}

      {!review && !state.can_post && state.message && (
        <p className={state.code === 'not_yet' ? 'review-wait' : 'muted'}>
          {state.code === 'not_yet' ? `${formatMonthDay(state.available_on)}から投稿できます（購入完了から10日後）。` : state.message}
        </p>
      )}

      {formOpen && (
        <form className="form" onSubmit={handleSubmit} noValidate>
          <div className="field">
            <span className="field-label" id="review-rating-label">星の評価（必須）</span>
            <StarInput name="review-rating" value={rating} onChange={setRating} invalid={(fieldErrors.rating ?? []).length > 0} />
            <FieldMessages messages={fieldErrors.rating ?? []} />
          </div>
          <div className="field">
            <label htmlFor="review-body">レビュー本文（必須）</label>
            <textarea
              id="review-body"
              rows={5}
              value={body}
              onChange={(e) => setBody(e.target.value)}
              aria-invalid={(fieldErrors.body ?? []).length > 0 || tooLong}
            />
            <p className={tooLong ? 'hint error-text' : 'hint'}>
              {tooLong ? `${body.length - REVIEW_BODY_MAX}文字オーバーしています` : `残り${REVIEW_BODY_MAX - body.length}文字`}（{REVIEW_BODY_MAX}文字まで）
            </p>
            <FieldMessages messages={fieldErrors.body ?? []} />
          </div>
          <p className="hint">レビューはプログラムの詳細ページに、ニックネームとともに公開されます。</p>
          <div className="button-row">
            {editing && (
              <button type="button" className="button secondary" onClick={() => setEditing(false)} disabled={sending}>
                キャンセル
              </button>
            )}
            <button type="submit" className="button" disabled={sending || tooLong}>
              {sending ? '送信中…' : review ? '更新する' : '投稿する'}
            </button>
          </div>
        </form>
      )}
    </section>
  )
}
