import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import { exerciseSpec, formatDateTime, formatPrice } from '../../types/program'
import { MealNote, WellnessNotice } from '../../components/WellnessNotice'
import { REFUND_STATUS_BADGE, type Purchase } from '../../types/refund'
import { ReportButton } from '../../components/ReportButton'
import { PurchaseReviewSection } from './PurchaseReviewSection'
import './refund.css'

// 購入したプログラムの閲覧。閲覧権限がない場合（返金審査中・返金完了）は、サーバーが内容を返さない。
export function PurchaseDetailPage() {
  const { id = '' } = useParams()
  const [purchase, setPurchase] = useState<Purchase | null>(null)
  const [error, setError] = useState('')

  useEffect(() => {
    api
      .get<{ purchase: Purchase }>(`/api/my/purchases/${id}`)
      .then((d) => setPurchase(d.purchase))
      .catch((e: unknown) => setError(e instanceof ApiError ? e.message : '読み込みに失敗しました。'))
  }, [id])

  if (error) {
    return (
      <>
        <Alert kind="error">{error}</Alert>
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
      <h1 className="program-title">{purchase.title}</h1>
      <p className="hint">
        注文番号 <span className="mono">{purchase.order_number}</span> ・ {formatDateTime(purchase.purchased_at)} 購入 ・{' '}
        {formatPrice(purchase.price) ?? '—'}（{purchase.payment_method_label}）
      </p>
      {purchase.seller?.nickname && (
        <p className="hint purchase-seller">
          販売者：
          {purchase.seller.public_id ? (
            <Link to={`/sellers/${purchase.seller.public_id}`}>{purchase.seller.nickname}</Link>
          ) : (
            purchase.seller.nickname
          )}
          {purchase.seller.withdrawn && '（購入時点の内容は引き続き閲覧・記録できます）'}
        </p>
      )}

      <p className="demo-note">デモのため実際の決済・返金は行われません（デモ注文です）。</p>

      {r && (
        <div className="alert alert-info refund-status-line">
          返金申請：<span className={REFUND_STATUS_BADGE[r.status]}>{r.status_label}</span>{' '}
          <Link to={`/purchases/${purchase.id}/refund`}>申請の状況を見る</Link>
        </div>
      )}

      {purchase.viewable && purchase.content ? (
        <section className="card purchased-view">
          <div className="watermark" aria-hidden="true">
            {Array.from({ length: 12 }, (_, i) => (
              <span key={i}>
                {purchase.watermark?.nickname ?? '購入者'} ・ No.…{purchase.watermark?.order_suffix}
              </span>
            ))}
          </div>
          <p className="copy-notice">無断での複製・転載・配布を禁止します。</p>
          {purchase.wellness_notice && <WellnessNotice text={purchase.wellness_notice} />}
          {purchase.program_id && (
            <ReportButton
              target={{ target_kind: 'program', program_id: purchase.program_id }}
              label="無断転載を見つけたら運営へ通報する"
              defaultReason="copyright"
            />
          )}
          {purchase.content.days.map((day, i) => (
            <div key={i} className="program-section">
              <h2 className="day-title">{day.name}</h2>
              {day.note && <p className="hint pre-wrap">{day.note}</p>}
              <ol className="exercise-list">
                {day.exercises.map((ex) => (
                  <li key={ex.key}>
                    <div className="exercise-name">{ex.name}</div>
                    <div className="exercise-spec">{exerciseSpec(ex)}</div>
                    {ex.note && <div className="hint pre-wrap">{ex.note}</div>}
                  </li>
                ))}
              </ol>
              <MealNote text={day.meal_note} />
            </div>
          ))}
          <p className="hint">購入時点の内容です。販売者が後から編集しても変わりません。</p>
          <div className="button-row button-row-wrap">
            <Link className="button secondary" to="/training/new">
              トレーニングを記録する
            </Link>
            {purchase.refund.can_request && (
              <Link className="button secondary" to={`/purchases/${purchase.id}/refund`}>
                返金を申請する
              </Link>
            )}
          </div>
        </section>
      ) : (
        <section className="card view-blocked">
          <h2>このプログラムは閲覧できません</h2>
          <p>{purchase.view_blocked_reason}</p>
        </section>
      )}

      <PurchaseReviewSection purchaseId={purchase.id} />
    </>
  )
}
