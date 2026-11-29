import { useState, type FormEvent } from 'react'
import { formatPrice, type PublicProgramDetail } from '../../../types/program'
import { digitsOnly, validateRefund, type BankErrors, type BankForm } from '../demoValidation'
import type { DemoOrder } from '../types'

type Props = {
  program: PublicProgramDetail
  order: DemoOrder
  onBack: () => void
  onSubmitted: () => void
}

const EMPTY_BANK: BankForm = { bankName: '', branchName: '', accountType: '', accountNumber: '', accountHolder: '' }

// 5. 返金申請（デモ）
// - Card orders: refunded to the original payment, so no bank details are asked.
// - Konbini orders: bank details are needed for the refund transfer. In production this is entered on the
//   payment service's (Stripe's) own screen and never stored by the app. Here the fields only show the flow:
//   the values stay in this component, are not sent or stored, and are discarded on submit/unmount.
export function RefundStep({ program, order, onBack, onSubmitted }: Props) {
  const needsBank = order.method === 'konbini'
  const [reason, setReason] = useState('')
  const [bank, setBank] = useState<BankForm>(EMPTY_BANK)
  const [errors, setErrors] = useState<BankErrors>({})

  const setB = (key: keyof BankForm, value: string) => setBank({ ...bank, [key]: value })

  const fillDemo = () => {
    setBank({ bankName: 'デモ銀行', branchName: 'サンプル支店', accountType: 'ordinary', accountNumber: '0000000', accountHolder: 'デモ タロウ' })
    setErrors({})
  }

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    const found = validateRefund(reason, needsBank ? bank : null)
    setErrors(found)
    if (Object.keys(found).length > 0) return
    // Discard everything before leaving. Nothing is sent anywhere.
    setReason('')
    setBank(EMPTY_BANK)
    onSubmitted()
  }

  return (
    <>
      <h1 className="demo-title">返金申請（デモ）</h1>

      <section className="card">
        <dl className="details">
          <dt>注文番号</dt>
          <dd className="demo-mono">{order.number}</dd>
          <dt>プログラム</dt>
          <dd>{program.title}</dd>
          <dt>返金予定額</dt>
          <dd>{formatPrice(program.price ?? 0)}（全額・返金手数料なし）</dd>
          <dt>申請期限</dt>
          <dd>購入完了から72時間以内</dd>
        </dl>
      </section>

      <form className="card form" onSubmit={handleSubmit} noValidate autoComplete="off">
        <div className="field">
          <label htmlFor="demo-refund-reason">返金を申請する理由（必須）</label>
          <textarea
            id="demo-refund-reason"
            rows={4}
            maxLength={1000}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            aria-invalid={!!errors.reason}
          />
          <p className="demo-field-error" aria-live="polite">{errors.reason ?? ''}</p>
        </div>

        {needsBank ? (
          <fieldset className="fieldset demo-bank">
            <legend>返金先の銀行口座（コンビニ決済の返金に必要）</legend>
            <div className="demo-bank-note">
              <strong>本番では、口座情報は決済サービス（Stripe）の画面で入力し、program fitness には保存しません。</strong>
              この画面は返金手続きの流れを示すデモです。実際の口座情報は入力しないでください。
            </div>
            <button type="button" className="button secondary small" onClick={fillDemo}>
              デモ用の値を入力
            </button>
            <div className="field-row">
              <BankField id="bankName" label="銀行名" value={bank.bankName} error={errors.bankName} onChange={(v) => setB('bankName', v)} placeholder="デモ銀行" />
              <BankField id="branchName" label="支店名" value={bank.branchName} error={errors.branchName} onChange={(v) => setB('branchName', v)} placeholder="サンプル支店" />
            </div>
            <div className="field-row">
              <div className="field">
                <label htmlFor="demo-bank-type">口座種別</label>
                <select id="demo-bank-type" value={bank.accountType} onChange={(e) => setB('accountType', e.target.value)} aria-invalid={!!errors.accountType}>
                  <option value="">選択してください</option>
                  <option value="ordinary">普通</option>
                  <option value="checking">当座</option>
                </select>
                <p className="demo-field-error" aria-live="polite">{errors.accountType ?? ''}</p>
              </div>
              <BankField
                id="accountNumber"
                label="口座番号（7桁）"
                value={bank.accountNumber}
                error={errors.accountNumber}
                onChange={(v) => setB('accountNumber', digitsOnly(v).slice(0, 7))}
                placeholder="0000000"
                inputMode="numeric"
              />
            </div>
            <BankField id="accountHolder" label="口座名義（全角カタカナ）" value={bank.accountHolder} error={errors.accountHolder} onChange={(v) => setB('accountHolder', v)} placeholder="デモ タロウ" />
          </fieldset>
        ) : (
          <div className="demo-bank-note">
            クレジットカード決済の返金は、<strong>元のカードへの返金</strong>になります。銀行口座の入力は不要です。
            カード会社によって、明細に反映されるまでの日数が異なります。
          </div>
        )}

        <ol className="demo-timeline" aria-label="返金の流れ">
          <li>購入者が72時間以内に申請（この画面）</li>
          <li>販売者が5日以内に運営へ審査を申請（期限内に申請がない場合は運営が直接審査）</li>
          <li>運営が5営業日以内に判断</li>
          <li>承認後5営業日以内に返金処理を開始</li>
        </ol>
        <p className="hint">審査中は、このプログラムを閲覧できなくなります。否認された場合は閲覧を再開できます。</p>

        <div className="demo-actions">
          <button type="button" className="button secondary" onClick={onBack}>
            ← 注文内容に戻る
          </button>
          <button type="submit" className="button">
            返金を申請する（デモ）
          </button>
        </div>
      </form>
    </>
  )
}

function BankField(props: {
  id: string
  label: string
  value: string
  error?: string
  placeholder?: string
  inputMode?: 'numeric'
  onChange: (v: string) => void
}) {
  return (
    <div className="field">
      <label htmlFor={`demo-bank-${props.id}`}>{props.label}</label>
      <input
        id={`demo-bank-${props.id}`}
        autoComplete="off"
        inputMode={props.inputMode}
        placeholder={props.placeholder}
        value={props.value}
        onChange={(e) => props.onChange(e.target.value)}
        aria-invalid={!!props.error}
      />
      <p className="demo-field-error" aria-live="polite">{props.error ?? ''}</p>
    </div>
  )
}
