import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatDateTime, formatPrice } from '../../types/program'
import { decisionText, REFUND_STATUS_BADGE, REFUND_TEXT_MAX_LENGTH, remainingText, type SellerRefundRequest } from '../../types/refund'
import '../purchases/refund.css'
import { useConfirm } from '../../components/confirm'

// 販売者：返金申請の詳細と、運営への意見・対応申請（返金申請の時刻から120時間以内。期限ちょうどまで送信可）
export function SalesRefundDetailPage() {
  const confirm = useConfirm()
  const { id = '' } = useParams()
  const [req, setReq] = useState<SellerRefundRequest | null>(null)
  const [loadError, setLoadError] = useState('')
  const [opinion, setOpinion] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [message, setMessage] = useState('')
  const [sending, setSending] = useState(false)

  useEffect(() => {
    api
      .get<{ refund_request: SellerRefundRequest }>(`/api/my/sales_refund_requests/${id}`)
      .then((d) => setReq(d.refund_request))
      .catch((e: unknown) => setLoadError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [id])

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    setFieldErrors({})
    if (!opinion.trim()) {
      setFieldErrors({ seller_opinion: ['販売者の意見・対応内容を入力してください'] })
      return
    }
    if (!(await confirm({ message: '運営へ送信しますか？送信後は変更できません。', confirmLabel: '送信する' }))) return
    setSending(true)
    try {
      const data = await api.post<{ message: string; refund_request: SellerRefundRequest }>(
        `/api/my/sales_refund_requests/${id}/respond`,
        { seller_opinion: opinion },
      )
      setReq(data.refund_request)
      setMessage(data.message)
    } catch (err) {
      if (err instanceof ApiError) {
        setError(err.message)
        setFieldErrors(err.fieldErrors)
      } else setError('送信に失敗しました。')
    } finally {
      setSending(false)
    }
  }

  if (loadError) {
    return (
      <>
        <Alert kind="error">{loadError}</Alert>
        <Link to="/sales/refunds">← 返金申請一覧</Link>
      </>
    )
  }
  if (!req) return <p className="muted">読み込み中…</p>

  return (
    <>
      <p className="meta">
        <Link to="/sales/refunds">← 返金申請一覧</Link>
      </p>
      <h1>返金申請の詳細</h1>
      <p className="demo-note">デモのため実際の返金は行われません（売上も変動しません）。購入者のお名前・連絡先・カード情報・口座情報は表示されません。</p>
      <Alert kind="success">{message}</Alert>
      <Alert kind="error">{error}</Alert>

      <section className="card">
        <p>
          <span className={REFUND_STATUS_BADGE[req.status]}>{req.status_label}</span>
          {req.exception && <span className="badge pending">72時間経過後の例外申請（運営が登録）</span>}
        </p>
        <dl className="details">
          <dt>プログラム</dt>
          <dd>{req.program_title}</dd>
          <dt>注文番号</dt>
          <dd className="mono">{req.order_number}</dd>
          <dt>金額</dt>
          <dd>{formatPrice(req.price) ?? '—'}</dd>
          <dt>購入日時</dt>
          <dd>{formatDateTime(req.purchased_at)}</dd>
          <dt>申請日時</dt>
          <dd>{formatDateTime(req.requested_at)}</dd>
          <dt>申請理由</dt>
          <dd className="pre-wrap">{req.reason}</dd>
          <dt>対応期限</dt>
          <dd>
            {formatDateTime(req.seller_deadline_at)}（申請から120時間。この時刻まで送信できます）{' '}
            {req.can_respond ? <strong>{remainingText(req.seller_deadline_at)}</strong> : !req.responded && <span className="badge pending">期限切れ</span>}
          </dd>
          <dt>運営の判断</dt>
          <dd>
            {decisionText(req.decision)}
            {req.decided_at && <span className="hint">（{formatDateTime(req.decided_at)}）</span>}
          </dd>
        </dl>
      </section>

      {req.responded ? (
        <section className="card">
          <h2>運営へ送信した意見・対応内容</h2>
          <p className="pre-wrap">{req.seller_opinion}</p>
          <p className="hint">送信日時：{req.seller_responded_at && formatDateTime(req.seller_responded_at)}。運営が最終判断します。</p>
        </section>
      ) : req.can_respond ? (
        <form className="card form" onSubmit={handleSubmit} noValidate>
          <h2>運営へ意見・対応申請を送る</h2>
          <TextAreaField
            label="販売者の意見・対応内容（必須）"
            name="seller_opinion"
            rows={5}
            maxLength={REFUND_TEXT_MAX_LENGTH}
            value={opinion}
            onChange={(e) => setOpinion(e.target.value)}
            errors={fieldErrors}
            hint={`${opinion.length} / ${REFUND_TEXT_MAX_LENGTH}文字。返金に対する意見や事実関係を記入してください。`}
          />
          <button type="submit" className="button" disabled={sending}>
            {sending ? '送信中…' : '運営へ送信する'}
          </button>
        </form>
      ) : (
        <section className="card">
          <button type="button" className="button" disabled>
            送信期限を過ぎました
          </button>
          <p className="hint">対応期限を過ぎたため、販売者からの送信は締め切りました。運営が直接審査します。</p>
        </section>
      )}
    </>
  )
}
