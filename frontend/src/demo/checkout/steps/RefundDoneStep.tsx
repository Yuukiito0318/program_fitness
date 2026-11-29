import type { DemoOrder } from '../types'

// 返金申請の受付完了（デモ）。入力された理由・口座情報は前の画面で破棄済み。
export function RefundDoneStep({ order, onBackToOrder, onRestart }: { order: DemoOrder; onBackToOrder: () => void; onRestart: () => void }) {
  return (
    <>
      <div className="demo-result ok">
        <div className="demo-result-icon" aria-hidden="true">✓</div>
        <div>
          <p className="demo-result-label">返金申請を受け付けました（デモ）</p>
          <p className="demo-result-sub">実際の返金は行われません。入力された理由と口座情報は破棄しました。</p>
        </div>
      </div>

      <section className="card">
        <div className="demo-order-head">
          <h2>この後の流れ</h2>
          <span className="demo-badge">デモ注文 {order.number}</span>
        </div>
        <ol className="demo-timeline status">
          <li className="done">返金申請（受付済み）— 審査中はプログラムを閲覧できません</li>
          <li>販売者の審査申請（5日以内）</li>
          <li>運営の判断（5営業日以内）。結果はメールでお知らせします</li>
          <li>
            {order.method === 'card'
              ? '承認後、元のカードへ返金（承認から5営業日以内に処理開始）'
              : '承認後、決済サービスから届く案内に従って返金先を確認し、振込（振込手数料は運営負担）'}
          </li>
        </ol>
      </section>

      <div className="demo-actions">
        <button type="button" className="button secondary" onClick={onBackToOrder}>
          注文内容に戻る
        </button>
        <button type="button" className="button" onClick={onRestart}>
          最初からもう一度試す
        </button>
      </div>
    </>
  )
}
