import { useState } from 'react'
import { formatPrice } from '../../../types/program'
import { DEMO_KONBINI_MIN_PRICE, KONBINI_UNAVAILABLE_REASON } from '../demoValidation'
import type { DemoMethod } from '../types'

type Props = {
  price: number
  initial: DemoMethod | null
  onNext: (method: DemoMethod) => void
  onBack: () => void
}

// 2. 支払い方法の選択（デモ）
// Provisional rule: card for every price; konbini only for 1,000 JPY or more. Below that, the konbini option
// stays visible but disabled, with the reason shown (not presented as a Stripe minimum amount).
export function MethodStep({ price, initial, onNext, onBack }: Props) {
  const konbiniAvailable = price >= DEMO_KONBINI_MIN_PRICE
  const [method, setMethod] = useState<DemoMethod | null>(
    initial === 'konbini' && !konbiniAvailable ? null : initial,
  )

  return (
    <>
      <h1 className="demo-title">支払い方法の選択</h1>
      <p className="muted">お支払い金額：{formatPrice(price)}</p>

      <fieldset className="demo-methods">
        <legend className="visually-hidden">支払い方法</legend>
        <label className={method === 'card' ? 'demo-method selected' : 'demo-method'}>
          <input type="radio" name="demo-method" checked={method === 'card'} onChange={() => setMethod('card')} />
          <span className="demo-method-icon" aria-hidden="true">💳</span>
          <span>
            <strong>クレジットカード</strong>
            <span className="hint">すぐに購入完了になります（Visa / Mastercard のテスト番号）</span>
          </span>
        </label>

        <label
          className={!konbiniAvailable ? 'demo-method disabled' : method === 'konbini' ? 'demo-method selected' : 'demo-method'}
          aria-disabled={!konbiniAvailable}
        >
          <input
            type="radio"
            name="demo-method"
            checked={method === 'konbini'}
            disabled={!konbiniAvailable}
            onChange={() => setMethod('konbini')}
            aria-describedby={konbiniAvailable ? undefined : 'demo-konbini-unavailable'}
          />
          <span className="demo-method-icon" aria-hidden="true">🏪</span>
          <span>
            <strong>
              コンビニ決済{!konbiniAvailable && <span className="demo-unavailable-tag">選択できません</span>}
            </strong>
            {konbiniAvailable ? (
              <span className="hint">店舗でお支払い後に購入完了になります（支払期限あり）</span>
            ) : (
              <span id="demo-konbini-unavailable" className="demo-unavailable-reason">
                {KONBINI_UNAVAILABLE_REASON}
              </span>
            )}
          </span>
        </label>
      </fieldset>

      <div className="demo-actions">
        <button type="button" className="button secondary" onClick={onBack}>
          ← 購入内容の確認に戻る
        </button>
        <button
          type="button"
          className="button"
          disabled={!method || (method === 'konbini' && !konbiniAvailable)}
          onClick={() => method && onNext(method)}
        >
          次へ
        </button>
      </div>
    </>
  )
}
