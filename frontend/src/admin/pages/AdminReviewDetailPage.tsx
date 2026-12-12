import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { StarDisplay } from '../../components/Stars'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { REVIEW_STATUS_BADGE } from '../../types/review'
import { formatDateTime } from '../format'
import type { AdminReviewDetail } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; review?: AdminReviewDetail; error?: string }

// レビュー詳細と削除（削除理由は必須・確認してから実行）。閲覧と削除は運営操作履歴に記録されます。
export function AdminReviewDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ review: AdminReviewDetail }>(`/api/admin/reviews/${id}`)
      .then((data) => setLoaded({ key, review: data.review }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const r = loaded?.review
  if (!loaded || (!r && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!r) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/reviews">レビュー一覧へ</Link>
      </>
    )
  }

  const user = (u: AdminReviewDetail['author']) =>
    u ? (
      <>
        <Link to={`/admin/users/${u.id}`}>{u.nickname ?? '（ニックネーム未設定）'}</Link> #{u.id}
        {u.email_address && <div className="muted">{u.email_address}</div>}
      </>
    ) : (
      <span className="muted">—</span>
    )

  return (
    <>
      <p className="meta">
        <Link to="/admin/reviews">← レビュー一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={REVIEW_STATUS_BADGE[r.status]}>{r.status_label}</span>
          <span>No.{r.id}</span>
        </div>
        <p>
          <StarDisplay rating={r.rating} size="large" /> <strong>{r.rating} / 5</strong>
        </p>
        <p className="pre-wrap break">{r.body}</p>
        <p className="hint">
          投稿 {formatDateTime(r.created_at)}
          {r.edited_at && `（編集済み：${formatDateTime(r.edited_at)}）`}
        </p>
      </section>

      <div className="admin-columns">
        <section className="card">
          <h2>対象</h2>
          <dl className="details">
            <dt>プログラム</dt>
            <dd className="break">
              {r.program_title}
              {!r.program_public && <div className="muted">（現在は公開されていません）</div>}
            </dd>
            <dt>注文</dt>
            <dd className="break">
              <Link to={`/admin/orders/${r.purchase_id}`}>{r.order_number}</Link>
              <div className="muted">購入完了 {formatDateTime(r.purchased_at)}</div>
            </dd>
            <dt>返金申請</dt>
            <dd>{r.refund_status_label ?? <span className="muted">申請なし</span>}</dd>
            <dt>投稿者</dt>
            <dd className="break">{user(r.author)}</dd>
            <dt>販売者</dt>
            <dd className="break">{user(r.seller)}</dd>
          </dl>
          {!r.personal_info_visible && <p className="hint">個人情報の閲覧権限がないため、メールアドレスは表示されません。</p>}
        </section>

        <section className="card">
          <h2>対応履歴</h2>
          <dl className="details">
            <dt>投稿</dt>
            <dd>{formatDateTime(r.created_at)}</dd>
            {r.edited_at && (
              <>
                <dt>最終編集</dt>
                <dd>{formatDateTime(r.edited_at)}</dd>
              </>
            )}
            {r.deleted_by_author_at && (
              <>
                <dt>本人が削除</dt>
                <dd>{formatDateTime(r.deleted_by_author_at)}</dd>
              </>
            )}
            {r.removed_at && (
              <>
                <dt>運営が削除</dt>
                <dd>
                  {formatDateTime(r.removed_at)}（{r.removed_by}）
                </dd>
                <dt>削除理由</dt>
                <dd className="pre-wrap break">{r.removal_reason}</dd>
              </>
            )}
          </dl>
          {r.status === 'hidden_refunded' && <p className="hint">返金が完了したため、公開画面には表示されていません（データは残しています）。</p>}
        </section>
      </div>

      {r.removable ? (
        <RemovalForm reviewId={r.id} onDone={(m) => { setFlash(m); setVersion((v) => v + 1) }} />
      ) : (
        !r.removed_at && (
          <section className="card">
            <p className="muted">投稿者が削除したレビューのため、運営による削除はできません。</p>
          </section>
        )
      )}
    </>
  )
}

function RemovalForm({ reviewId, onDone }: { reviewId: number; onDone: (message: string) => void }) {
  const confirm = useConfirm()
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [sending, setSending] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    if (!reason.trim()) {
      setFieldErrors({ removal_reason: ['削除理由を入力してください'] })
      return
    }
    setFieldErrors({})
    if (!(await confirm({ message: 'このレビューを削除しますか？\n公開画面から消え、この注文では再投稿できなくなります。元に戻すことはできません。', confirmLabel: '削除する', danger: true }))) return
    setSending(true)
    try {
      const data = await api.post<{ message: string }>(`/api/admin/reviews/${reviewId}/removal`, { removal_reason: reason })
      onDone(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('削除に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  return (
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>レビューを削除する</h2>
      <Alert kind="error">{error}</Alert>
      <TextAreaField label="削除理由（必須・運営内部）" name="removal_reason" rows={3} value={reason}
        onChange={(e) => setReason(e.target.value)} errors={fieldErrors}
        hint="削除者と削除日時も記録されます。投稿者には表示されません。" />
      <button type="submit" className="button danger-solid" disabled={sending}>
        {sending ? '処理中…' : '削除する'}
      </button>
    </form>
  )
}
