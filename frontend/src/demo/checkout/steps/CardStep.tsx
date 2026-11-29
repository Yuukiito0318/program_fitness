import { useEffect, useRef, useState, type FormEvent } from 'react'
import { formatPrice } from '../../../types/program'
import {
  DEMO_CARDS,
  digitsOnly,
  formatCardNumber,
  formatExpiry,
  validateCard,
  type CardErrors,
  type CardForm,
} from '../demoValidation'

type Props = {
  price: number
  onBack: () => void
  onPaid: () => void
}

const EMPTY: CardForm = { name: '', number: '', expiry: '', cvc: '' }

// 3. クレジットカード入力（デモ）
// Card details stay in this component's state only. They are never sent, logged, or stored, and they are
// discarded when this component unmounts (moving to the completion screen or leaving the page).
// Inputs use autoComplete="off" and no "cc-*" hints so the browser does not offer to save them.
export function CardStep({ price, onBack, onPaid }: Props) {
  const [form, setForm] = useState<CardForm>(EMPTY)
  const [errors, setErrors] = useState<CardErrors>({})
  const [touched, setTouched] = useState<Partial<Record<keyof CardForm, boolean>>>({})
  const [declined, setDeclined] = useState(false)
  const [processing, setProcessing] = useState(false)
  const timer = useRef<number | undefined>(undefined)

  useEffect(() => () => window.clearTimeout(timer.current), [])

  const set = (key: keyof CardForm, value: string) => {
    const next = { ...form, [key]: value }
    setForm(next)
    setDeclined(false)
    if (touched[key]) setErrors(validateCard(next))
  }
  const blur = (key: keyof CardForm) => {
    setTouched({ ...touched, [key]: true })
    setErrors(validateCard(form))
  }

  const fillTestCard = (number: string) => {
    setForm({ name: 'TARO FITNESS', number: formatCardNumber(number), expiry: '12/30', cvc: '123' })
    setErrors({})
    setTouched({})
    setDeclined(false)
  }

  const clear = () => {
    setForm(EMPTY)
    setErrors({})
    setTouched({})
    setDeclined(false)
  }

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    const found = validateCard(form)
    setErrors(found)
    setTouched({ name: true, number: true, expiry: true, cvc: true })
    if (Object.keys(found).length > 0) return

    setProcessing(true)
    // Simulated processing time. No network request is made.
    timer.current = window.setTimeout(() => {
      setProcessing(false)
      if (digitsOnly(form.number) === DEMO_CARDS.declined) {
        setDeclined(true)
        setForm({ ...form, cvc: '' })
        return
      }
      setForm(EMPTY) // discard before leaving
      onPaid()
    }, 1200)
  }

  const show = (key: keyof CardForm) => (touched[key] ? errors[key] : undefined)

  return (
    <>
      <h1 className="demo-title">クレジットカード情報の入力</h1>

      <div className="card demo-testcards">
        <p>
          <strong>審査・確認用のテストカード</strong>（実在しないテスト用の番号です）
        </p>
        <div className="demo-testcard-buttons">
          <button type="button" className="button secondary small" onClick={() => fillTestCard(DEMO_CARDS.success)}>
            成功する番号を入力（Visa）
          </button>
          <button type="button" className="button secondary small" onClick={() => fillTestCard(DEMO_CARDS.declined)}>
            拒否される番号を入力
          </button>
        </div>
        <p className="hint">
          成功：4242 4242 4242 4242 / 5555 5555 5555 4444、拒否：4000 0000 0000 0002（有効期限は未来の月、セキュリティコードは任意の3桁）
        </p>
      </div>

      <form className="card form demo-card-form" onSubmit={handleSubmit} noValidate autoComplete="off">
        {declined && (
          <div className="alert alert-error" role="alert">
            カードが拒否されました（デモ）。別のカードを入力するか、支払い方法を変更してください。
          </div>
        )}
        <div className="field">
          <label htmlFor="demo-card-name">カード名義（半角英字）</label>
          <input
            id="demo-card-name"
            autoComplete="off"
            spellCheck={false}
            placeholder="TARO FITNESS"
            value={form.name}
            onChange={(e) => set('name', e.target.value.toUpperCase())}
            onBlur={() => blur('name')}
            aria-invalid={!!show('name')}
            aria-describedby="demo-card-name-error"
          />
          <FieldError id="demo-card-name-error" message={show('name')} />
        </div>
        <div className="field">
          <label htmlFor="demo-card-number">カード番号</label>
          <input
            id="demo-card-number"
            inputMode="numeric"
            autoComplete="off"
            placeholder="4242 4242 4242 4242"
            value={form.number}
            onChange={(e) => set('number', formatCardNumber(e.target.value))}
            onBlur={() => blur('number')}
            aria-invalid={!!show('number')}
            aria-describedby="demo-card-number-error"
          />
          <FieldError id="demo-card-number-error" message={show('number')} />
        </div>
        <div className="field-row">
          <div className="field">
            <label htmlFor="demo-card-expiry">有効期限（月/年）</label>
            <input
              id="demo-card-expiry"
              inputMode="numeric"
              autoComplete="off"
              placeholder="12/30"
              value={form.expiry}
              onChange={(e) => set('expiry', formatExpiry(e.target.value))}
              onBlur={() => blur('expiry')}
              aria-invalid={!!show('expiry')}
              aria-describedby="demo-card-expiry-error"
            />
            <FieldError id="demo-card-expiry-error" message={show('expiry')} />
          </div>
          <div className="field">
            <label htmlFor="demo-card-cvc">セキュリティコード</label>
            <input
              id="demo-card-cvc"
              type="password"
              inputMode="numeric"
              autoComplete="off"
              placeholder="3桁"
              value={form.cvc}
              onChange={(e) => set('cvc', digitsOnly(e.target.value).slice(0, 3))}
              onBlur={() => blur('cvc')}
              aria-invalid={!!show('cvc')}
              aria-describedby="demo-card-cvc-error"
            />
            <FieldError id="demo-card-cvc-error" message={show('cvc')} />
          </div>
        </div>

        <button type="submit" className="button demo-pay-button" disabled={processing}>
          {processing ? (
            <>
              <span className="demo-spinner" aria-hidden="true" /> 処理中（デモ）…
            </>
          ) : (
            `${formatPrice(price)}を支払う（デモ）`
          )}
        </button>
        <div className="demo-subactions">
          <button type="button" className="link-button" onClick={clear} disabled={processing}>
            入力をクリア
          </button>
          <button type="button" className="link-button" onClick={onBack} disabled={processing}>
            ← 支払い方法を変更する
          </button>
        </div>
      </form>
    </>
  )
}

function FieldError({ id, message }: { id: string; message?: string }) {
  return (
    <p id={id} className="demo-field-error" aria-live="polite">
      {message ?? ''}
    </p>
  )
}
