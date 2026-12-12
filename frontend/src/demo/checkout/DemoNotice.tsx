import './demo-checkout.css'

/** Prominent notice shown on every demo checkout screen, and (with its own title) on the sales / payment screens. */
export function DemoNotice({ title, detail }: { title?: string; detail?: string }) {
  return (
    <div className="demo-notice" role="note">
      <span className="demo-notice-tag">DEMO</span>
      <div>
        <strong>{title ?? 'デモです。実際の請求・決済・返金は発生しません。'}</strong>
        <p>
          {detail ??
            '実際のカード番号・セキュリティコード・銀行口座情報は入力しないでください。入力内容はこの画面の中だけで使い、サーバーへの送信や保存は行いません。購入を完了すると、「どのプログラムを」「どの支払い方法で」の2つだけを送り、デモ注文として購入履歴に保存します（開発環境のみ）。'}
        </p>
      </div>
    </div>
  )
}

const STEPS = ['購入内容の確認', '支払い方法', '支払い情報', '完了'] as const

/** Progress indicator: 0 = confirm, 1 = method, 2 = details, 3 = done. */
export function DemoStepper({ current }: { current: 0 | 1 | 2 | 3 }) {
  return (
    <ol className="demo-stepper" aria-label="手続きの進み具合">
      {STEPS.map((label, i) => (
        <li key={label} className={i < current ? 'done' : i === current ? 'current' : ''} aria-current={i === current ? 'step' : undefined}>
          <span className="demo-step-dot">{i < current ? '✓' : i + 1}</span>
          <span className="demo-step-label">{label}</span>
        </li>
      ))}
    </ol>
  )
}
