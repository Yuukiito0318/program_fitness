// Client-side checks for the checkout DEMO. Nothing here talks to a server or a payment service.

/** Test card numbers accepted by the demo (well-known public test numbers, not real cards). */
export const DEMO_CARDS = {
  success: '4242424242424242',
  successMastercard: '5555555555554444',
  declined: '4000000000000002',
} as const

const ACCEPTED_CARD_NUMBERS: string[] = Object.values(DEMO_CARDS)

export const digitsOnly = (v: string) => v.replace(/\D/g, '')

/** "4242424242424242" -> "4242 4242 4242 4242" (max 16 digits). */
export function formatCardNumber(v: string): string {
  return digitsOnly(v).slice(0, 16).replace(/(\d{4})(?=\d)/g, '$1 ')
}

/** "1228" -> "12/28" */
export function formatExpiry(v: string): string {
  const d = digitsOnly(v).slice(0, 4)
  return d.length > 2 ? `${d.slice(0, 2)}/${d.slice(2)}` : d
}

function luhnValid(number: string): boolean {
  let sum = 0
  let double = false
  for (let i = number.length - 1; i >= 0; i--) {
    let n = Number(number[i])
    if (double) {
      n *= 2
      if (n > 9) n -= 9
    }
    sum += n
    double = !double
  }
  return sum % 10 === 0
}

export type CardForm = { name: string; number: string; expiry: string; cvc: string }
export type CardErrors = Partial<Record<keyof CardForm, string>>

export function validateCard(form: CardForm, now = new Date()): CardErrors {
  const errors: CardErrors = {}

  const name = form.name.trim()
  if (!name) errors.name = 'カード名義を入力してください'
  else if (!/^[A-Za-z][A-Za-z .'-]{0,49}$/.test(name)) errors.name = 'カード名義は半角英字（ローマ字）で入力してください'

  const number = digitsOnly(form.number)
  if (!number) errors.number = 'カード番号を入力してください'
  else if (number.length < 14 || number.length > 16 || !luhnValid(number)) errors.number = 'カード番号の形式が正しくありません'
  else if (!ACCEPTED_CARD_NUMBERS.includes(number))
    errors.number = 'このデモではテスト用カード番号のみ使用できます（実際のカード番号は入力しないでください）'

  const expiry = digitsOnly(form.expiry)
  if (!expiry) errors.expiry = '有効期限を入力してください'
  else if (expiry.length !== 4) errors.expiry = '有効期限は「月/年」（例：12/30）の形式で入力してください'
  else {
    const month = Number(expiry.slice(0, 2))
    const year = 2000 + Number(expiry.slice(2))
    if (month < 1 || month > 12) errors.expiry = '有効期限の月が正しくありません'
    else {
      const endOfMonth = new Date(year, month, 0, 23, 59, 59)
      if (endOfMonth < now) errors.expiry = '有効期限が過ぎています'
      else if (year > now.getFullYear() + 20) errors.expiry = '有効期限が正しくありません'
    }
  }

  const cvc = digitsOnly(form.cvc)
  if (!cvc) errors.cvc = 'セキュリティコードを入力してください'
  else if (cvc.length !== 3) errors.cvc = 'セキュリティコードは3桁の数字で入力してください'

  return errors
}

export type BankForm = { bankName: string; branchName: string; accountType: string; accountNumber: string; accountHolder: string }
export type BankErrors = Partial<Record<keyof BankForm | 'reason', string>>

export function validateRefund(reason: string, bank: BankForm | null): BankErrors {
  const errors: BankErrors = {}
  if (!reason.trim()) errors.reason = '返金を申請する理由を入力してください'
  else if (reason.length > 1000) errors.reason = '理由は1000文字以内で入力してください'
  if (!bank) return errors

  if (!bank.bankName.trim()) errors.bankName = '銀行名を入力してください'
  if (!bank.branchName.trim()) errors.branchName = '支店名を入力してください'
  if (!bank.accountType) errors.accountType = '口座種別を選択してください'
  if (!bank.accountNumber) errors.accountNumber = '口座番号を入力してください'
  else if (!/^\d{7}$/.test(bank.accountNumber)) errors.accountNumber = '口座番号は7桁の数字で入力してください'
  if (!bank.accountHolder.trim()) errors.accountHolder = '口座名義を入力してください'
  else if (!/^[ァ-ヶー　 ・（）()．.]+$/.test(bank.accountHolder.trim()))
    errors.accountHolder = '口座名義は全角カタカナで入力してください'
  return errors
}

/** Random digits for demo numbers (order / payment numbers). Not stored anywhere. */
export function randomDigits(length: number): string {
  const values = new Uint32Array(length)
  crypto.getRandomValues(values)
  return Array.from(values, (v) => String(v % 10)).join('')
}

export function demoOrderNumber(now = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, '0')
  return `DEMO-${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}-${randomDigits(4)}`
}

/** Spec (追補): 運営手数料 8%（1円未満切り捨て）、残りが販売者の売上分（決済手数料控除前）. */
export function feeBreakdown(price: number) {
  const platformFee = Math.floor((price * 8) / 100)
  return { platformFee, sellerShare: price - platformFee }
}

/**
 * Provisional rule (docs 追補 4章): konbini payment is selectable for programs priced 1,000 JPY or more.
 * This is program fitness's own provisional rule until the Stripe Connect contract terms are confirmed —
 * it is NOT a minimum amount set by Stripe, and must not be displayed as one.
 */
export const DEMO_KONBINI_MIN_PRICE = 1000

export const KONBINI_UNAVAILABLE_REASON =
  'このデモでは、コンビニ決済は1,000円以上のプログラムで利用できます。実際の条件はStripe Connectの審査・契約後に確定します。'
