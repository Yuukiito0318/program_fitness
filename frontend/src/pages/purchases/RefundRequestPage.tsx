import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDateTime, formatPrice } from '../../types/program'
import {
  decisionText,
  REFUND_STATUS_BADGE,
  REFUND_TEXT_MAX_LENGTH,
  remainingText,
  type BuyerRefund,
  type Purchase,
} from '../../types/refund'
import './refund.css'
import { useConfirm } from '../../components/confirm'

// 返金申請（購入者）。購入完了から72時間以内に理由を入力して申請 → 審査状況・結果を確認。
// Demo: only the state changes. No refund is processed; no card or bank details are asked for.
export function RefundRequestPage() {
  const confirm = useConfirm()
  const { id = '' } = useParams()
  const [purchase, setPurchase] = useState<Purchase | null>(null)
  const [loadError, setLoadError] = useState('')
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    api
      .get<{ purchase: Purchase }>(`/api/my/purchases/${id}`)
      .then((d) => setPurchase(d.purchase))
      .catch((e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [id])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    setFieldErrors({})
    if (!reason.trim()) {
      setFieldErrors({ reason: ['返金理由を入力してください'] })
      return
    }
    if (!(await confirm({ message: '返金を申請しますか？\n審査中はこのプログラムを閲覧できなくなります。申請は取り消せません。', confirmLabel: '申請する', danger: true }))) return
    setSubmitting(true)
    try {
      const data = await api.post<{ message: string; purchase: Purchase }>(`/api/my/purchases/${id}/refund_request`, { reason })
      setPurchase(data.purchase)
      setMessage(data.message)
      setReason('')
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('送信に失敗しました。')
    } finally {
      setSubmitting(false)
    }
  }

  if (loadError) {
    return (
      <>
        <Alert kind="error">{loadError}</Alert>
        <Link to="/purchases">← 購入履歴</Link>
      </>
    )
  }
  if (!purchase) return <p className="muted">読み込み中…</p>
  const r = purchase.refund.request

  return (
    <>
      <p className="meta">
        <Link to="/purchases">← 購入履歴</Link>
      </p>
      <h1>返金申請</h1>
      <p className="demo-note">デモです。状態だけが変わり、実際の返金は行われません。カード情報・口座情報の入力はありません。</p>
      <Alert kind="success">{message}</Alert>
      <Alert kind="error">{error}</Alert>

      <section className="card">
        <h2>対象の購入</h2>
        <dl className="details">
          <dt>プログラム</dt>
          <dd>{purchase.title}</dd>
          <dt>注文番号</dt>
          <dd className="mono">{purchase.order_number}</dd>
          <dt>購入完了日時</dt>
          <dd>{formatDateTime(purchase.purchased_at)}</dd>
          <dt>金額</dt>
          <dd>{formatPrice(purchase.price) ?? '—'}</dd>
          <dt>申請期限</dt>
          <dd>
            {formatDateTime(purchase.refund.deadline_at)}（購入完了から72時間）{' '}
            {purchase.refund.window_open ? (
              <strong>{remainingText(purchase.refund.deadline_at)}</strong>
            ) : (
              <span className="badge pending">期限切れ</span>
            )}
          </dd>
        </dl>
      </section>

      {r ? (
        <RefundStatusCard refund={r} />
      ) : purchase.refund.can_request ? (
        <form className="card form" onSubmit={handleSubmit} noValidate>
          <h2>返金の理由</h2>
          <TextAreaField
            label="返金理由（必須）"
            name="reason"
            rows={5}
            maxLength={REFUND_TEXT_MAX_LENGTH}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            errors={fieldErrors}
            hint={`${reason.length} / ${REFUND_TEXT_MAX_LENGTH}文字。販売者と運営が確認します。`}
          />
          <ul className="refund-notes hint">
            <li>申請すると審査中になり、審査が終わるまでこのプログラムを閲覧できません。</li>
            <li>販売者が申請から120時間（5日）以内に運営へ意見・対応申請を送り、運営が最終判断します。</li>
            <li>承認されると返金完了（このデモでは状態のみ）となり、閲覧は停止されたままです。却下されると再び閲覧できます。</li>
          </ul>
          <button type="submit" className="button" disabled={submitting}>
            {submitting ? '送信中…' : '返金を申請する'}
          </button>
        </form>
      ) : (
        <section className="card">
          <button type="button" className="button" disabled>
            {purchase.refund.window_open ? '返金申請できません' : '返金申請の期限切れ'}
          </button>
          <p className="hint">
            {purchase.refund.window_open
              ? '閲覧権限が有効ではないため、返金申請できません。'
              : '購入完了から72時間を過ぎたため、返金申請はできません。特別な事情がある場合はお問い合わせください。'}
          </p>
          {!purchase.refund.window_open && (
            <Link className="button secondary" to="/inquiries/new">
              お問い合わせ
            </Link>
          )}
        </section>
      )}
    </>
  )
}

function RefundStatusCard({ refund: r }: { refund: BuyerRefund }) {
  const steps = [
    { label: '申請受付', done: true, at: r.requested_at },
    { label: '販売者確認', done: r.status !== 'seller_reviewing', at: null },
    { label: '運営審査', done: r.decision !== null, at: null },
    { label: r.decision === 'rejected' ? '返金却下' : '返金完了（デモ）', done: r.decision !== null, at: r.decided_at },
  ]
  return (
    <section className="card">
      <h2>審査状況</h2>
      <p>
        <span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>
      </p>
      <ol className="refund-steps">
        {steps.map((s) => (
          <li key={s.label} className={s.done ? 'done' : ''}>
            <span>{s.label}</span>
            {s.at && <time className="hint">{formatDateTime(s.at)}</time>}
          </li>
        ))}
      </ol>
      <dl className="details">
        <dt>申請日時</dt>
        <dd>{formatDateTime(r.requested_at)}</dd>
        <dt>申請理由</dt>
        <dd className="pre-wrap">{r.reason}</dd>
        <dt>運営からの結果</dt>
        <dd>
          {decisionText(r.decision)}
          {r.decided_at && <span className="hint">（{formatDateTime(r.decided_at)}）</span>}
        </dd>
      </dl>
      {r.status === 'refunded' && (
        <p className="hint">デモのため実際の返金は行われていません。本番ではカードは元の決済へ返金されます（反映時期はカード会社により異なります）。</p>
      )}
      {r.status === 'rejected' && <p className="hint">返金は却下されました。プログラムを再び閲覧できます。</p>}
      {(r.status === 'seller_reviewing' || r.status === 'operator_reviewing') && (
        <p className="hint">審査中は、このプログラムを閲覧できません。</p>
      )}
    </section>
  )
}
