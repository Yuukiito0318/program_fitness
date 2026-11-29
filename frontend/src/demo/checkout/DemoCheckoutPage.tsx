import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { useAuth } from '../../auth/AuthContext'
import { Alert } from '../../components/Form'
import { api, ApiError } from '../../lib/api'
import type { PublicProgramDetail } from '../../types/program'
import { DemoNotice, DemoStepper } from './DemoNotice'
import { DEMO_KONBINI_MIN_PRICE, demoOrderNumber, randomDigits } from './demoValidation'
import { CardStep } from './steps/CardStep'
import { CompleteStep } from './steps/CompleteStep'
import { ConfirmStep } from './steps/ConfirmStep'
import { KonbiniStep } from './steps/KonbiniStep'
import { MethodStep } from './steps/MethodStep'
import { RefundDoneStep } from './steps/RefundDoneStep'
import { RefundStep } from './steps/RefundStep'
import type { DemoMethod, DemoOrder, KonbiniStoreId } from './types'
import './demo-checkout.css'

type Step = 'confirm' | 'method' | 'card' | 'konbini' | 'complete' | 'refund' | 'refund_done'
type Loaded = { id: string; program?: PublicProgramDetail; error?: string }

const STEPPER: Record<Step, 0 | 1 | 2 | 3> = {
  confirm: 0, method: 1, card: 2, konbini: 2, complete: 3, refund: 3, refund_done: 3,
}

/**
 * Checkout DEMO (/programs/:id/purchase-demo). No real payment.
 *
 * Safety:
 * - The only server request is reading the public program (GET /api/programs/:id). Card / bank inputs are
 *   never sent to Rails or any external service (no Stripe, no API keys).
 * - Inputs live in React state inside each step component only: not in the URL, cookies, localStorage,
 *   or sessionStorage. Card details are cleared before the completion screen; everything is discarded
 *   when leaving or reloading the page.
 * - The demo order (number DEMO-…) exists only in memory and is never saved, so it cannot mix with real
 *   purchase / sales / refund data.
 */
export function DemoCheckoutPage() {
  const { id = '' } = useParams()
  const navigate = useNavigate()
  const { user } = useAuth()
  const [loaded, setLoaded] = useState<Loaded | null>(null)
  const [step, setStep] = useState<Step>('confirm')
  const [method, setMethod] = useState<DemoMethod | null>(null)
  const [order, setOrder] = useState<DemoOrder | null>(null)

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
    setStep('confirm')
  }

  const completeCard = () => {
    const now = new Date()
    setOrder({ number: demoOrderNumber(now), method: 'card', status: 'card_paid', createdAt: now, paidAt: now })
    setStep('complete')
  }

  const issueKonbini = (storeId: KonbiniStoreId) => {
    const now = new Date()
    const deadline = new Date(now)
    deadline.setDate(deadline.getDate() + 3)
    deadline.setHours(23, 59, 0, 0)
    setOrder({
      number: demoOrderNumber(now),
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

  const simulateKonbiniPayment = () => {
    if (!order) return
    setOrder({ ...order, status: 'konbini_paid', paidAt: new Date() })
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
            // Provisional rule: konbini only for 1,000 JPY or more (also enforced in MethodStep).
            if (m === 'konbini' && program.price! < DEMO_KONBINI_MIN_PRICE) return
            setMethod(m)
            setStep(m === 'card' ? 'card' : 'konbini')
          }}
        />
      )}
      {step === 'card' && <CardStep price={program.price} onBack={() => setStep('method')} onPaid={completeCard} />}
      {step === 'konbini' && <KonbiniStep price={program.price} onBack={() => setStep('method')} onIssue={issueKonbini} />}
      {step === 'complete' && order && (
        <CompleteStep
          program={program}
          order={order}
          onSimulateKonbiniPayment={simulateKonbiniPayment}
          onRefund={() => setStep('refund')}
          onRestart={restart}
        />
      )}
      {step === 'refund' && order && (
        <RefundStep program={program} order={order} onBack={() => setStep('complete')} onSubmitted={() => setStep('refund_done')} />
      )}
      {step === 'refund_done' && order && (
        <RefundDoneStep order={order} onBackToOrder={() => setStep('complete')} onRestart={restart} />
      )}
    </div>
  )
}
