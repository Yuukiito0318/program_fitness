import { useState } from 'react'
import { Link } from 'react-router'
import { formatPrice, type PublicProgramDetail } from '../../../types/program'
import type { DemoOrderSave } from '../demoOrderApi'
import { SellerNotificationPanel } from '../SellerNotificationPanel'
import { sellerNotificationsFor } from '../sellerNotifications'
import { KONBINI_STORES, type DemoOrder } from '../types'

type Props = {
  program: PublicProgramDetail
  order: DemoOrder
  save: DemoOrderSave
  onSimulateKonbiniPayment: () => void
  onRestart: () => void
}

const pad = (n: number) => String(n).padStart(2, '0')
const fmt = (d: Date) => `${d.getFullYear()}/${pad(d.getMonth() + 1)}/${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`

// 6. 完了画面（カード決済完了 / コンビニ支払い待ち / コンビニ支払い完了）
// The demo order is saved by the server (card: on payment, konbini: on the simulated store payment).
// If it was refused (email not verified, purchase requirements, …), the reason is shown and no order exists.
export function CompleteStep({ program, order, save, onSimulateKonbiniPayment, onRestart }: Props) {
  const awaiting = order.status === 'awaiting_payment'
  const store = order.konbini && KONBINI_STORES.find((s) => s.id === order.konbini!.storeId)
  const [view, setView] = useState<'buyer' | 'seller'>('buyer')
  const sellerNotified = sellerNotificationsFor(order).length > 0
  const saved = save.status === 'saved' ? save.order : null
  const refusal = save.status === 'refused' ? save.refusal : null

  const orderNumberText =
    order.number ?? (awaiting ? 'お支払いの完了後に発行されます' : save.status === 'saving' ? '発行中…' : '発行されていません')

  return (
    <>
      <div className="view-tabs" role="tablist" aria-label="表示する画面">
        <button type="button" role="tab" aria-selected={view === 'buyer'} className={view === 'buyer' ? 'active' : ''} onClick={() => setView('buyer')}>
          購入者の画面
        </button>
        <button type="button" role="tab" aria-selected={view === 'seller'} className={view === 'seller' ? 'active' : ''} onClick={() => setView('seller')}>
          販売者の画面（デモ）
          {sellerNotified && <span className="view-tab-badge" aria-label="通知あり">1</span>}
        </button>
      </div>

      {view === 'seller' ? (
        <>
          <SellerNotificationPanel program={program} order={order} />
          <div className="demo-actions">
            <button type="button" className="button secondary" onClick={() => setView('buyer')}>
              ← 購入者の画面に戻る
            </button>
          </div>
        </>
      ) : (
        <>
          {sellerNotified && (
            <div className="seller-notified-banner" role="status">
              <span>販売者に「{order.status === 'card_paid' ? '購入完了' : '支払い完了'}」の通知が届きました（デモ）</span>
              <button type="button" className="link-button" onClick={() => setView('seller')}>
                販売者の画面を見る →
              </button>
            </div>
          )}

          <SaveStatus save={save} awaiting={awaiting} />

          <div className={awaiting ? 'demo-result pending' : refusal ? 'demo-result pending' : 'demo-result ok'}>
            <div className="demo-result-icon" aria-hidden="true">
              {awaiting ? '⏳' : refusal ? '!' : '✓'}
            </div>
            <div>
              <p className="demo-result-label">
                {order.status === 'card_paid' && 'カード決済が完了しました（デモ）'}
                {order.status === 'awaiting_payment' && 'ご注文を受け付けました。お支払いをお待ちしています（デモ）'}
                {order.status === 'konbini_paid' && 'コンビニでのお支払いが完了しました（デモ）'}
              </p>
              <p className="demo-result-sub">
                {awaiting
                  ? 'コンビニでお支払いが完了するまで、購入完了にはならず、注文も作成されません。'
                  : saved
                    ? 'デモ注文として購入履歴に保存されました（実際の決済はありません）。'
                    : refusal
                      ? '注文は作成されていません（デモ）。'
                      : 'デモ注文を保存しています…'}
              </p>
            </div>
          </div>

          <section className="card">
            <div className="demo-order-head">
              <h2>ご注文内容</h2>
              <span className="demo-badge">デモ注文</span>
            </div>
            <dl className="details">
              <dt>注文番号</dt>
              <dd className="demo-mono">{orderNumberText}</dd>
              <dt>プログラム</dt>
              <dd>{program.title}</dd>
              <dt>販売者</dt>
              <dd>{program.creator.nickname ?? '名前未設定'}</dd>
              <dt>お支払い金額</dt>
              <dd>{formatPrice(saved?.price ?? program.price ?? 0)}</dd>
              <dt>支払い方法</dt>
              <dd>{order.method === 'card' ? 'クレジットカード（テストカード）' : `コンビニ決済（${store?.name}）`}</dd>
              <dt>状態</dt>
              <dd>
                <span className={awaiting ? 'badge pending' : 'badge ok'}>
                  {order.status === 'card_paid' ? '決済完了' : awaiting ? '支払い待ち' : '支払い完了'}
                </span>
              </dd>
              <dt>{order.method === 'konbini' ? '支払い番号の発行日時' : '注文日時'}</dt>
              <dd>{fmt(order.createdAt)}</dd>
              {order.paidAt && (
                <>
                  <dt>購入完了日時</dt>
                  <dd>{fmt(order.paidAt)}</dd>
                </>
              )}
            </dl>
          </section>

          {awaiting && order.konbini && (
            <section className="card demo-konbini-slip">
              <h2>{store?.name}でのお支払い方法</h2>
              <div className="demo-slip-numbers">
                <div>
                  <span className="hint">支払い番号（デモ用）</span>
                  <strong className="demo-mono demo-big">{order.konbini.paymentNumber}</strong>
                </div>
                <div>
                  <span className="hint">確認番号（デモ用）</span>
                  <strong className="demo-mono demo-big">{order.konbini.confirmationNumber}</strong>
                </div>
                <div>
                  <span className="hint">支払期限</span>
                  <strong className="demo-big">{fmt(order.konbini.deadline)}</strong>
                </div>
              </div>
              <ol className="demo-steps-list">
                <li>{store?.name}の店舗で、店頭端末またはレジにて「インターネットでの代金支払い」を選びます。</li>
                <li>上記の支払い番号と確認番号を入力（または提示）します。</li>
                <li>発行された用紙をレジに持参し、{formatPrice(program.price ?? 0)}を現金で支払います。</li>
                <li>お支払いが確認されると購入完了になり、プログラムを閲覧できるようになります。</li>
              </ol>
              <p className="hint">
                ※ 手順はデモ用の例です。実際の手順は決済サービスの案内に従います。この番号では実際に支払えません。
                支払い待ちの状態はこの画面の中だけにあり、再読み込みすると消えます。
              </p>
              <div className="demo-simulate">
                <p>
                  <strong>審査・確認用の操作</strong>：店舗での支払いが完了したものとして、デモ注文を作成します（この時刻が購入完了日時になります）。
                </p>
                <button type="button" className="button" onClick={onSimulateKonbiniPayment}>
                  【デモ】店舗での支払いを完了したことにする
                </button>
              </div>
            </section>
          )}

          {saved && (
            <section className="card">
              <h2>購入後にできること</h2>
              <ul className="demo-list">
                <li>購入履歴から、購入したプログラム（購入時点の内容）を閲覧できます。閲覧画面には購入者名と注文番号の一部が透かしで表示されます。</li>
                <li>購入したプログラムの種目について、トレーニングメモを記録できます。</li>
                <li>購入完了から72時間以内であれば、購入履歴から理由を添えて返金を申請できます（デモのため実際の返金は行われません）。</li>
              </ul>
              <div className="demo-link-grid">
                <Link className="button" to={`/purchases/${saved.purchase_id}`}>
                  購入したプログラムを見る
                </Link>
                <Link className="button secondary" to="/purchases">
                  購入履歴
                </Link>
                <Link className="button secondary" to="/training/new">
                  トレーニングメモを記録する
                </Link>
                <Link className="button secondary" to={`/purchases/${saved.purchase_id}/refund`}>
                  購入履歴から返金を申請する
                </Link>
              </div>
            </section>
          )}

          <div className="demo-actions">
            <Link className="button secondary" to={`/programs/${program.id}`}>
              プログラム詳細に戻る
            </Link>
            <button type="button" className="button" onClick={onRestart}>
              最初からもう一度試す
            </button>
          </div>
        </>
      )}
    </>
  )
}

function SaveStatus({ save, awaiting }: { save: DemoOrderSave; awaiting: boolean }) {
  if (awaiting) {
    return <div className="alert alert-info">お支払いが完了するまで、デモ注文は作成されません（未払い中は購入完了として扱いません）。</div>
  }
  if (save.status === 'saving') return <div className="alert alert-info" role="status">デモ注文を保存しています…</div>
  if (save.status === 'saved') {
    return (
      <div className="alert alert-success" role="status">
        デモ注文として購入履歴に保存されました（実際の決済はありません）。注文番号：<strong className="demo-mono">{save.order.order_number}</strong>
      </div>
    )
  }
  if (save.status === 'refused') {
    const r = save.refusal
    return (
      <div className="alert alert-error" role="alert">
        <p>
          <strong>注文は作成されていません（デモ）。</strong>
        </p>
        <p>{r.message}</p>
        {r.code === 'email_not_verified' && (
          <p>
            登録時に送信されたメールのリンクを開いて確認してください。<Link to="/profile">マイページ</Link>から確認メールを再送できます。
          </p>
        )}
        {r.code === 'already_purchased' && r.purchaseId && (
          <p>
            <Link to={`/purchases/${r.purchaseId}`}>購入履歴で確認する</Link>
          </p>
        )}
      </div>
    )
  }
  return null
}
