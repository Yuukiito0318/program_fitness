import { formatPrice, type PublicProgramDetail } from '../../types/program'
import { feeBreakdown } from './demoValidation'
import { sellerNotificationsFor } from './sellerNotifications'
import type { DemoOrder } from './types'

const pad = (n: number) => String(n).padStart(2, '0')
const fmt = (d: Date) => `${d.getFullYear()}/${pad(d.getMonth() + 1)}/${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`

// Seller-side view of the demo order (demo notification). Nothing is sent, emailed, or stored.

const statusLabel = (order: DemoOrder) =>
  order.status === 'card_paid' ? '購入完了' : order.status === 'awaiting_payment' ? '支払い待ち' : '支払い完了'

export function SellerNotificationPanel({ program, order }: { program: PublicProgramDetail; order: DemoOrder }) {
  const notifications = sellerNotificationsFor(order)
  const price = program.price ?? 0
  const { platformFee, sellerShare } = feeBreakdown(price)
  const awaiting = order.status === 'awaiting_payment'

  return (
    <div className="seller-view">
      <div className="seller-view-head">
        <div>
          <span className="seller-view-label">{program.creator.nickname ?? '販売者'} さん（販売者）</span>
          <strong>販売者にはこのように通知されます（デモ）</strong>
        </div>
        <span className="demo-badge">デモ通知</span>
      </div>
      <p className="hint seller-view-note">
        この画面は説明用の表示です。実際には、販売者の「通知」に届きます（メールは送りません）。購入者のお名前・メールアドレス・カード情報・口座情報は販売者に表示されません。
      </p>

      <h3 className="seller-view-subtitle">通知</h3>
      {notifications.length === 0 ? (
        <div className="seller-empty">
          <p>まだ通知はありません。</p>
          {!awaiting && !order.number && (
            <p className="hint">注文が作成されていないため、販売者への通知はありません（デモ）。</p>
          )}
          {awaiting && (
            <p className="hint">
              コンビニ決済は支払い待ちのため、販売者への通知はまだ送られていません。本番では、購入者の支払い（入金）が確認された後に通知します。
            </p>
          )}
        </div>
      ) : (
        <ul className="seller-notifications">
          {notifications.map((n) => (
            <li key={n.kind} className="seller-notification">
              <span className="seller-notification-dot" aria-hidden="true" />
              <div>
                <div className="seller-notification-head">
                  <strong>{n.title}</strong>
                  <time dateTime={n.at.toISOString()}>{fmt(n.at)}</time>
                </div>
                <p>{n.body}</p>
                <dl className="seller-notification-details">
                  <div>
                    <dt>プログラム</dt>
                    <dd>{program.title}</dd>
                  </div>
                  <div>
                    <dt>注文番号</dt>
                    <dd className="demo-mono">{order.number}</dd>
                  </div>
                </dl>
              </div>
            </li>
          ))}
        </ul>
      )}

      <h3 className="seller-view-subtitle">注文の状況</h3>
      <dl className="details seller-order">
        <dt>プログラム</dt>
        <dd>{program.title}</dd>
        <dt>注文番号</dt>
        <dd className="demo-mono">{order.number ?? '（未発行）'}</dd>
        <dt>購入日時</dt>
        <dd>{fmt(order.createdAt)}</dd>
        {order.method === 'konbini' && order.paidAt && (
          <>
            <dt>支払い完了日時</dt>
            <dd>{fmt(order.paidAt)}</dd>
          </>
        )}
        <dt>支払い方法</dt>
        <dd>{order.method === 'card' ? 'クレジットカード' : 'コンビニ決済'}</dd>
        <dt>支払い状態</dt>
        <dd>
          <span className={awaiting ? 'badge pending' : 'badge ok'}>{statusLabel(order)}</span>
        </dd>
        <dt>販売価格</dt>
        <dd>{formatPrice(price)}</dd>
        <dt>運営手数料（8%）</dt>
        <dd>{formatPrice(platformFee)}</dd>
        <dt>販売者分</dt>
        <dd>
          {formatPrice(sellerShare)}
          <span className="hint">（決済手数料を差し引く前）</span>
        </dd>
        <dt>決済手数料・受取額</dt>
        <dd className="muted">Stripe Connect の契約条件が決まった後に確定します（デモでは表示しません）</dd>
      </dl>
    </div>
  )
}
