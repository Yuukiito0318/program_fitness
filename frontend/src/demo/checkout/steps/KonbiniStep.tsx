import { useState } from 'react'
import { formatPrice } from '../../../types/program'
import { KONBINI_STORES, type KonbiniStoreId } from '../types'

type Props = {
  price: number
  onBack: () => void
  onIssue: (storeId: KonbiniStoreId) => void
}

// 4. コンビニ決済：コンビニの選択（デモ）。銀行口座情報は求めない。
export function KonbiniStep({ price, onBack, onIssue }: Props) {
  const [storeId, setStoreId] = useState<KonbiniStoreId | null>(null)

  return (
    <>
      <h1 className="demo-title">コンビニ決済</h1>
      <p className="muted">お支払い金額：{formatPrice(price)}</p>

      <section className="card">
        <h2>お支払いするコンビニを選んでください</h2>
        <div className="demo-stores" role="radiogroup" aria-label="コンビニ">
          {KONBINI_STORES.map((s) => (
            <label key={s.id} className={storeId === s.id ? 'demo-store selected' : 'demo-store'}>
              <input type="radio" name="demo-store" checked={storeId === s.id} onChange={() => setStoreId(s.id)} />
              <span>{s.name}</span>
            </label>
          ))}
        </div>
        <ul className="demo-list">
          <li>次の画面で、支払い番号と支払期限（3日後）を発行します（デモ用の番号です）。</li>
          <li>お支払いが完了するまで、購入完了にはなりません。</li>
          <li>支払期限を過ぎると、注文は自動的にキャンセルされます。</li>
        </ul>
      </section>

      <div className="demo-actions">
        <button type="button" className="button secondary" onClick={onBack}>
          ← 支払い方法を変更する
        </button>
        <button type="button" className="button" disabled={!storeId} onClick={() => storeId && onIssue(storeId)}>
          支払い番号を発行する（デモ）
        </button>
      </div>
    </>
  )
}
