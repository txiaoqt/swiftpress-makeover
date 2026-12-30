'use client'

import { useEffect, useRef, useState } from 'react'
import { PaymentSandbox,useSimulationMode } from '@/components/order/payment-sandbox'
import { useRouter } from '@/web/nav'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'

import { formatPhp } from '../../../../../lib/order/registered-customer-book-binding-cost'
import { selectPaymentArrangement, readRegisteredCustomerPaymentState, startPayMongoCheckout, type PaymentState } from './actions'

import { FinancialSummary } from '../../../../../components/order/financial-summary'

const maximumVerificationAttempts = 40
const verificationIntervalMs = 3000

export function PaymentPanel({
  submissionId,
  initialState,
  returnedFromPayMongo,
}: {
  submissionId: string
  initialState: PaymentState
  returnedFromPayMongo: boolean
}) {
  const simulation=useSimulationMode()
  const router = useRouter()
  const inFlight = useRef(false)
  const [state, setState] = useState(initialState)
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')
  const [isOpeningCheckout, setIsOpeningCheckout] = useState(false)
  const [isVerifying, setIsVerifying] = useState(
    returnedFromPayMongo &&
      (initialState.paymentStatus === 'pending' || initialState.paymentStatus === null) &&
      !initialState.orderId && (initialState.financial?.unsafe_attempts ?? true),
  )

  const unsafeAttempts=state.financial?.unsafe_attempts ?? true

  useEffect(() => {
    if (state.orderId) {
      router.replace(`/orders/${state.orderId}?confirmed=1`)
      return
    }

    const shouldPoll = (state.paymentStatus === 'pending' && unsafeAttempts) ||
      (returnedFromPayMongo && state.paymentStatus === null)
    if (!shouldPoll) return

    let cancelled = false
    let attempts = 0
    let timer: number | undefined

    async function verifyAuthoritativeState() {
      const next = await readRegisteredCustomerPaymentState(submissionId)
      if (cancelled) return

      attempts += 1
      if (next?.orderId) {
        setState(next)
        router.replace(`/orders/${next.orderId}?confirmed=1`)
        return
      }

      if (next?.paymentStatus === 'failed' || next?.paymentStatus === 'expired') {
        setState(next)
        setIsVerifying(false)
        setMessageTone('error')
        setMessage('Payment was not completed. Your locked order is safe and you may try again.')
        return
      }
      if (next?.financial && !next.financial.unsafe_attempts) {
        setState(next);setIsVerifying(false);return
      }
      if (next?.paymentStatus === 'pending' || next?.paymentStatus === null) setState(next)

      if (attempts >= maximumVerificationAttempts) {
        setIsVerifying(false)
        setMessageTone('warning')
        setMessage('Payment is still pending confirmation. Refresh this page or reopen the existing checkout to continue.')
        return
      }

      timer = window.setTimeout(verifyAuthoritativeState, verificationIntervalMs)
    }

    void verifyAuthoritativeState()
    return () => {
      cancelled = true
      if (timer !== undefined) window.clearTimeout(timer)
    }
  }, [returnedFromPayMongo, router, state.orderId, state.paymentStatus, unsafeAttempts, submissionId])

  async function choose(arrangement: 'full'|'installments') {
    if (inFlight.current) return
    inFlight.current=true; setIsOpeningCheckout(true)
    try {
      const result=await selectPaymentArrangement(submissionId,arrangement)
      if (result.status==='success') {setState(s=>({...s,financial:result.state}));setMessage('Payment arrangement saved.')}
      else {setMessageTone('error');setMessage(result.message)}
    } catch {setMessageTone('error');setMessage('Payment arrangement is temporarily unavailable.')}
    finally {inFlight.current=false;setIsOpeningCheckout(false)}
  }

  async function pay() {
    if (inFlight.current) return
    inFlight.current = true
    setIsOpeningCheckout(true)
    setMessageTone('info')
    setMessage('Opening secure PayMongo checkout…')
    try {
      const result = await startPayMongoCheckout(submissionId)
      if (result.status === 'error') {
        setMessageTone('error')
        setMessage(result.message)
        return
      }
      window.location.assign(result.checkoutUrl)
    } catch {
      setMessageTone('error')
      setMessage('PayMongo could not be opened. Please try again.')
    } finally {
      inFlight.current = false
      setIsOpeningCheckout(false)
    }
  }

  return (
    <section className="customer-payment mx-auto mt-8 max-w-xl rounded-2xl bg-[#edf0ff] p-5 shadow-sm sm:p-8">
      {state.financial ? <FinancialSummary state={state.financial}/> : null}
      {state.financial?.bulk_eligible ? <fieldset disabled={isOpeningCheckout || state.financial.arrangement_locked || state.financial.unsafe_attempts} className="mb-5 mt-5 space-y-3 rounded-xl bg-white p-5"><legend className="font-bold text-[#19285f]">Choose your payment arrangement</legend>{(['full','installments'] as const).map(a=><label key={a} className="flex items-center gap-3"><input type="radio" name="payment-arrangement" value={a} checked={state.financial?.arrangement===a} onChange={()=>void choose(a)}/>{a==='full'?'Pay in Full - 100%':'Down Payment - 50%, Remaining Balance - 50%'}</label>)}</fieldset>:null}
      <div className="gcash-summary rounded-xl bg-white p-6 text-center shadow-sm">
        <div className="mx-auto flex size-16 items-center justify-center rounded-full bg-[#dff4ef] text-2xl font-bold text-teal-800" aria-hidden="true">G</div>
        <h2 className="mt-4 text-2xl font-bold text-[#19285f]">Online GCash</h2>
        {simulation===false ?         <p className="mt-2 text-slate-600">Pay securely on PayMongo’s hosted checkout.</p> : <p className="mt-2 text-slate-600">{simulation?'Simulated checkout. No funds are transferred.':'Verifying checkout availability...'}</p>}
        <p className="mt-6 text-sm text-slate-500">Amount to Pay</p>
        <p className="mt-1 text-3xl font-bold text-slate-950">{formatPhp(state.financial?.arrangement==='installments' ? state.financial.deposit_centavos/100 : state.totalAmount)}</p>
      </div>

      {simulation===true ? <PaymentSandbox submissionId={submissionId} label="Pay with GCash"
        kind={state.financial?.arrangement==='installments'?'deposit':'full'}
        amount={state.financial?.arrangement==='installments'?state.financial.deposit_centavos:Math.round(state.totalAmount*100)}
        disabled={!!(isVerifying||isOpeningCheckout||state.financial?.collection_blocked)} /> : simulation===false ? <>
      <button type="button" onClick={pay} disabled={isVerifying || isOpeningCheckout || state.financial?.collection_blocked} aria-busy={isVerifying || isOpeningCheckout} className="mt-6 flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white transition hover:bg-[#315fdc] disabled:cursor-wait disabled:opacity-60">
        {isVerifying ? 'Verifying payment…' : isOpeningCheckout ? 'Opening checkout…' : 'Pay with GCash'}
      </button>
      <p className="mt-4 text-center text-sm text-slate-600"><span className="sm:hidden">Your order is confirmed once SwiftPress verifies your payment with PayMongo.</span><span className="hidden sm:inline">Payment is confirmed only after SwiftPress receives and verifies PayMongo’s signed webhook.</span></p>
      </> : <button type="button" className="mt-3 w-full underline" onClick={()=>window.location.reload()}>Reload checkout</button>}
      {isVerifying ? <StatusNotice tone="info" role="status" className="mt-4 text-center font-medium">Verifying payment… This page will open your order automatically after authoritative confirmation.</StatusNotice> : null}
      {message ? <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-4 text-center font-medium">{message}</StatusNotice> : null}
    </section>
  )
}
