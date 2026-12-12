import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router'
import { Alert, FieldMessages, TextAreaField } from '../../components/Form'
import { api, ApiError, type FieldErrors } from '../../lib/api'
import { formatPrice } from '../../types/program'
import { REFUND_STATUS_BADGE, REFUND_TEXT_MAX_LENGTH } from '../../types/refund'
import { formatDateTime } from '../format'
import type { AdminRefundDetail } from '../types'
import { useConfirm } from '../../components/confirm'

type Loaded = { key: string; request?: AdminRefundDetail; error?: string }

// 返金審査（デモ）詳細：購入情報・購入者の理由・販売者の意見・72時間/120時間の期限・履歴の確認と最終判断。
// Viewing is recorded in the operator action log. Buttons are hidden without permission, and the API refuses too.
export function AdminRefundDetailPage() {
  const { id = '' } = useParams()
  const [version, setVersion] = useState(0)
  const key = `${id}:${version}`
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [flash, setFlash] = useState('')

  useEffect(() => {
    api
      .get<{ refund_request: AdminRefundDetail }>(`/api/admin/refund_requests/${id}`)
      .then((data) => setLoaded({ key, request: data.refund_request }))
      .catch((e: unknown) => setLoaded({ key, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id, key])

  const r = loaded?.request
  if (!loaded || (!r && loaded.key !== key)) return <p className="muted">読み込み中…</p>
  if (!r) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/admin/refunds">返金審査一覧へ</Link>
      </>
    )
  }

  const user = (u: AdminRefundDetail['buyer']) =>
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
        <Link to="/admin/refunds">← 返金審査一覧</Link>
      </p>
      <Alert kind="success">{flash}</Alert>

      <section className="card">
        <div className="news-meta">
          <span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>
          <span>No.{r.id}</span>
          {r.exception && <span className="badge ng">72時間経過後の例外申請</span>}
          {r.direct_review && <span className="badge pending">販売者の期限切れ・運営が直接審査</span>}
        </div>
        <h1 className="news-article-title">{r.program_title}</h1>
        <p className="hint">デモです。判断しても実際の返金処理は行われません。カード情報・口座情報は保存していません。</p>
      </section>

      <div className="admin-columns">
        <section className="card">
          <h2>購入情報</h2>
          <dl className="details">
            <dt>注文番号</dt>
            <dd className="break">{r.order_number}</dd>
            <dt>金額</dt>
            <dd>{formatPrice(r.price) ?? '—'}</dd>
            <dt>支払い方法</dt>
            <dd>{r.payment_method_label}</dd>
            <dt>購入完了</dt>
            <dd>{formatDateTime(r.purchased_at)}</dd>
            <dt>購入者</dt>
            <dd className="break">{user(r.buyer)}</dd>
            <dt>販売者</dt>
            <dd className="break">{user(r.seller)}</dd>
            <dt>閲覧</dt>
            <dd>{r.viewing_blocked ? <span className="badge ng">購入者は閲覧停止中</span> : <span className="badge ok">閲覧可（却下により回復）</span>}</dd>
          </dl>
          {!r.personal_info_visible && <p className="hint">個人情報の閲覧権限がないため、メールアドレスは表示されません。</p>}
        </section>

        <section className="card">
          <h2>期限</h2>
          <dl className="details">
            <dt>申請期限（72時間）</dt>
            <dd>
              {formatDateTime(r.purchase_deadline_at)}
              <div>
                {r.within_purchase_window ? (
                  <span className="badge ok">期限内の申請</span>
                ) : (
                  <span className="badge ng">期限後（例外申請）</span>
                )}
              </div>
            </dd>
            <dt>申請日時</dt>
            <dd>{formatDateTime(r.requested_at)}</dd>
            <dt>販売者の対応期限（申請から120時間）</dt>
            <dd>
              {formatDateTime(r.seller_deadline_at)}
              <div>
                {r.responded ? (
                  <span className="badge ok">期限内に対応申請あり</span>
                ) : r.seller_deadline_passed ? (
                  <span className="badge pending">期限切れ（未対応）</span>
                ) : (
                  <span className="badge pending">販売者の対応待ち</span>
                )}
              </div>
            </dd>
          </dl>
        </section>
      </div>

      <section className="card">
        <h2>購入者の返金理由</h2>
        <p className="pre-wrap break">{r.reason}</p>
        {r.exception && (
          <div className="card internal">
            <strong>例外として受け付けた理由（運営内部）</strong>
            <p className="pre-wrap break">{r.exception_reason}</p>
            <p className="hint">登録者：{r.exception_by ?? '—'}</p>
          </div>
        )}
      </section>

      <section className="card">
        <h2>販売者の意見・対応申請</h2>
        {r.seller_opinion ? (
          <>
            <p className="pre-wrap break">{r.seller_opinion}</p>
            <p className="hint">送信日時：{r.seller_responded_at && formatDateTime(r.seller_responded_at)}</p>
          </>
        ) : (
          <p className="muted">
            {r.seller_deadline_passed ? '期限内に販売者からの対応申請はありませんでした。運営が直接審査できます。' : 'まだ送信されていません。'}
          </p>
        )}
      </section>

      {r.decision ? (
        <section className="card">
          <h2>運営の判断</h2>
          <dl className="details">
            <dt>判断</dt>
            <dd>{r.decision === 'approved' ? '承認（返金完了・デモ）' : '却下（閲覧権限を回復）'}</dd>
            <dt>判断理由</dt>
            <dd className="pre-wrap break">{r.decision_reason}</dd>
            <dt>判断者</dt>
            <dd>{r.decided_by}</dd>
            <dt>判断日時</dt>
            <dd>{r.decided_at && formatDateTime(r.decided_at)}</dd>
          </dl>
        </section>
      ) : (
        <DecisionForm request={r} onDone={(message) => { setFlash(message); setVersion((v) => v + 1) }} />
      )}

      <section className="card">
        <h2>履歴</h2>
        <ul className="history">
          {r.events.map((e) => (
            <li key={e.id}>
              {formatDateTime(e.created_at)} {e.action_label} <span className="muted">（{e.actor}）</span>
            </li>
          ))}
        </ul>
      </section>
    </>
  )
}

function DecisionForm({ request: r, onDone }: { request: AdminRefundDetail; onDone: (message: string) => void }) {
  const confirm = useConfirm()
  const [decision, setDecision] = useState<'approved' | 'rejected' | ''>('')
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [sending, setSending] = useState(false)

  if (!r.can_decide) {
    return (
      <section className="card">
        <h2>運営の判断</h2>
        <p className="muted">返金申請を判断する権限がありません（閲覧のみ）。</p>
      </section>
    )
  }
  if (!r.decidable) {
    return (
      <section className="card">
        <h2>運営の判断</h2>
        <p className="muted">販売者の対応期限（{formatDateTime(r.seller_deadline_at)}）までは、販売者の意見・対応申請を待っています。期限後、または対応申請の後に判断できます。</p>
      </section>
    )
  }

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    const errors: FieldErrors = {}
    if (!decision) errors.decision = ['承認または却下を選んでください']
    if (!reason.trim()) errors.decision_reason = ['判断理由を入力してください']
    setFieldErrors(errors)
    if (Object.keys(errors).length > 0) return
    const label = decision === 'approved' ? '承認（返金完了・デモ）' : '却下（購入者の閲覧を回復）'
    if (!(await confirm({ message: `「${label}」で確定しますか？確定後は変更できません。`, confirmLabel: '確定する' }))) return
    setSending(true)
    try {
      const data = await api.post<{ message: string }>(`/api/admin/refund_requests/${r.id}/decision`, { decision, decision_reason: reason })
      onDone(data.message)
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
    <form className="card form danger-zone" onSubmit={handleSubmit} noValidate>
      <h2>運営の判断（最終判断）</h2>
      <Alert kind="error">{error}</Alert>
      <fieldset className="fieldset">
        <legend>判断</legend>
        <label className="radio-line">
          <input type="radio" name="decision" value="approved" checked={decision === 'approved'} onChange={() => setDecision('approved')} />
          承認する（返金完了・デモ。購入者の閲覧停止を確定）
        </label>
        <label className="radio-line">
          <input type="radio" name="decision" value="rejected" checked={decision === 'rejected'} onChange={() => setDecision('rejected')} />
          却下する（購入者の閲覧権限を回復）
        </label>
        <FieldMessages messages={fieldErrors.decision ?? []} />
      </fieldset>
      <TextAreaField
        label="判断理由（必須・運営内部）"
        name="decision_reason"
        rows={4}
        maxLength={REFUND_TEXT_MAX_LENGTH}
        value={reason}
        onChange={(e) => setReason(e.target.value)}
        errors={fieldErrors}
        hint={`${reason.length} / ${REFUND_TEXT_MAX_LENGTH}文字。判断者と判断日時も記録されます。`}
      />
      <button type="submit" className="button danger-solid" disabled={sending}>
        {sending ? '処理中…' : '判断を確定する'}
      </button>
    </form>
  )
}
