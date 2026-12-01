import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { useAuth } from '../../auth/AuthContext'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import type { PublicProgramDetail } from '../../types/program'
import { DemoNotice, DemoStepper } from './DemoNotice'
import { createDemoOrder, refusalFrom, type DemoOrderSave } from './demoOrderApi'
import { DEMO_KONBINI_MIN_PRICE, randomDigits } from './demoValidation'
import { CardStep } from './steps/CardStep'
import { CompleteStep } from './steps/CompleteStep'
import { ConfirmStep } from './steps/ConfirmStep'
import { KonbiniStep } from './steps/KonbiniStep'
import { MethodStep } from './steps/MethodStep'
import type { DemoMethod, DemoOrder, KonbiniStoreId } from './types'
import './demo-checkout.css'

type Step = 'confirm' | 'method' | 'card' | 'konbini' | 'complete'
type Loaded = { id: string; program?: PublicProgramDetail; error?: string }

const STEPPER: Record<Step, 0 | 1 | 2 | 3> = { confirm: 0, method: 1, card: 2, konbini: 2, complete: 3 }

/**
 * Checkout DEMO (/programs/:id/purchase-demo). Login required. No real payment, no external service.
 *
 * Safety:
 * - Server requests: reading the public program (GET /api/programs/:id), and — when the purchase completes —
 *   creating the demo order (POST /api/my/demo_orders) with ONLY the program id and the payment method label
 *   ("card" / "konbini"). The server decides the price and the purchase time, and creates the order only in
 *   development / test (404 elsewhere). See demoOrderApi.ts.
 * - Card number, expiry, security code, card holder and any other input stay in React state inside each step
 *   component only: never sent to Rails or any external service, and never put in the URL, cookies,
 *   localStorage or sessionStorage. Card details are cleared before the completion screen; everything is
 *   discarded when leaving or reloading the page.
 * - Card: the demo order is created when "pay" succeeds. Konbini: issuing the payment number does NOT create an
 *   order (unpaid = not purchased); it is created when the store payment is simulated. The awaiting-payment
 *   state exists only in this screen and disappears on reload.
 * - The old in-demo refund screens (with bank account fields) were removed; refunds are requested from the
 *   purchase history (refund request demo), which never asks for bank details.
 */
export function DemoCheckoutPage() {
  const { id = '' } = useParams()
  const navigate = useNavigate()
  const { user } = useAuth()
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [step, setStep] = useState<Step>('confirm')
  const [method, setMethod] = useState<DemoMethod | null>(null)
  const [order, setOrder] = useState<DemoOrder | null>(null)
  const [save, setSave] = useState<DemoOrderSave>({ status: 'idle' })

  useEffect(() => {
    api
      .get<{ program: PublicProgramDetail }>(`/api/programs/${id}`)
      .then((data) => setLoaded({ id, program: data.program }))
      .catch((e: unknown) => setLoaded({ id, error: e instanceof ApiError ? e.message : '読み込みに失敗しました。' }))
  }, [id])

  // Scroll to the top on each step so reviewers always see the step heading.
  useEffect(() => {
    window.scrollTo({ top: 0 })
  }, [step])

  if (loaded?.id !== id) return <p className="muted">読み込み中…</p>
  if (!loaded.program) {
    return (
      <>
        <Alert kind="error">{loaded.error}</Alert>
        <Link to="/programs">プログラムを探す</Link>
      </>
    )
  }
  const program = loaded.program
  if (program.price == null) {
    return <Alert kind="error">このプログラムは価格が設定されていないため、購入手続きのデモを利用できません。</Alert>
  }

  const restart = () => {
    setOrder(null)
    setMethod(null)
    setSave({ status: 'idle' })
    setStep('confirm')
  }

  // Sends only the program id and the payment method. The order number / purchase time come from the server.
  const saveOrder = async (m: DemoMethod) => {
    setSave({ status: 'saving' })
    try {
      const saved = await createDemoOrder(program.id, m)
      setSave({ status: 'saved', order: saved })
      setOrder((prev) => prev && { ...prev, number: saved.order_number, paidAt: new Date(saved.purchased_at) })
    } catch (e) {
      setSave({ status: 'refused', refusal: refusalFrom(e) })
    }
  }

  const completeCard = () => {
    const now = new Date()
    setOrder({ number: null, method: 'card', status: 'card_paid', createdAt: now, paidAt: now })
    setStep('complete')
    void saveOrder('card')
  }

  // Konbini: issuing the payment number creates no order (unpaid = not purchased).
  const issueKonbini = (storeId: KonbiniStoreId) => {
    const now = new Date()
    const deadline = new Date(now)
    deadline.setDate(deadline.getDate() + 3)
    deadline.setHours(23, 59, 0, 0)
    setSave({ status: 'idle' })
    setOrder({
      number: null,
      method: 'konbini',
      status: 'awaiting_payment',
      createdAt: now,
      paidAt: null,
      konbini: {
        storeId,
        paymentNumber: `${randomDigits(4)}-${randomDigits(4)}-${randomDigits(4)}`,
        confirmationNumber: randomDigits(6),
        deadline,
      },
    })
    setStep('complete')
  }

  // The simulated store payment completes the purchase: the demo order is created now.
  const simulateKonbiniPayment = () => {
    if (!order) return
    setOrder({ ...order, status: 'konbini_paid', paidAt: new Date() })
    void saveOrder('konbini')
  }

  return (
    <div className="demo-checkout">
      <p className="meta">
        <Link to={`/programs/${program.id}`}>← {program.title}</Link>
      </p>
      <DemoNotice />
      <DemoStepper current={STEPPER[step]} />

      {step === 'confirm' && (
        <ConfirmStep program={program} user={user} onNext={() => setStep('method')} onCancel={() => navigate(`/programs/${program.id}`)} />
      )}
      {step === 'method' && (
        <MethodStep
          price={program.price}
          initial={method}
          onBack={() => setStep('confirm')}
          onNext={(m) => {
            // Provisional rule: konbini only for 1,000 JPY or more (also enforced in MethodStep and on the server).
            if (m === 'konbini' && program.price! < DEMO_KONBINI_MIN_PRICE) return
            setMethod(m)
            setStep(m === 'card' ? 'card' : 'konbini')
          }}
        />
      )}
      {step === 'card' && <CardStep price={program.price} onBack={() => setStep('method')} onPaid={completeCard} />}
      {step === 'konbini' && <KonbiniStep price={program.price} onBack={() => setStep('method')} onIssue={issueKonbini} />}
      {step === 'complete' && order && (
        <CompleteStep program={program} order={order} save={save} onSimulateKonbiniPayment={simulateKonbiniPayment} onRestart={restart} />
      )}
    </div>
  )
}
