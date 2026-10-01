'use client'

import { useActionState, useRef, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'

import { confirmWalkInPaymentAction, type ConfirmWalkInPaymentState } from '../../app/staff/orders/[orderId]/actions'

const initialState: ConfirmWalkInPaymentState = { status: 'idle', message: '' }

export function WalkInPaymentConfirmation({
  orderId,
  orderReference,
  amount,
  method,
}: {
  orderId: string
  orderReference: string
  amount: string
  method: 'cash' | 'gcash_counter'
}) {
  const [confirming, setConfirming] = useState(false)
  const inFlight = useRef(false)
  const boundAction = confirmWalkInPaymentAction.bind(null, orderId)
  const [state, formAction, pending] = useActionState(boundAction, initialState)
  const methodLabel = method === 'cash' ? 'Cash' : 'Counter GCash'

  if (!confirming) {
    return <button type="button" onClick={() => setConfirming(true)} className="mt-5 min-h-11 w-full rounded-lg bg-[#315fdc] px-4 py-2.5 font-bold text-white hover:bg-[#2449b5] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-700">
      Confirm {methodLabel} Payment
    </button>
  }

  return <div className="mt-5 rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm text-slate-800">
    <h3 className="font-extrabold text-[#19285f]">Confirm payment received?</h3>
    <dl className="mt-3 grid gap-2 sm:grid-cols-2">
      <div><dt className="text-xs font-bold uppercase text-slate-500">Order</dt><dd className="font-semibold">{orderReference}</dd></div>
      <div><dt className="text-xs font-bold uppercase text-slate-500">Amount</dt><dd className="font-semibold">{amount}</dd></div>
      <div><dt className="text-xs font-bold uppercase text-slate-500">Method</dt><dd className="font-semibold">{methodLabel}</dd></div>
    </dl>
    <p className="mt-3">Confirm only after physically verifying receipt. This moves the order into the Standard Queue.</p>
    <form action={async (formData) => {
      if (inFlight.current) return
      inFlight.current = true
      try { await formAction(formData) } finally { inFlight.current = false }
    }} aria-busy={pending} className="mt-4 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
      <button type="button" disabled={pending} onClick={() => setConfirming(false)} className="min-h-11 rounded-lg border border-slate-400 bg-white px-4 font-bold text-slate-700 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-700 disabled:opacity-60">Cancel</button>
      <button type="submit" disabled={pending} className="min-h-11 rounded-lg bg-[#315fdc] px-4 font-bold text-white hover:bg-[#2449b5] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-blue-700 disabled:cursor-wait disabled:opacity-60">{pending ? 'Confirming…' : 'Confirm Payment'}</button>
    </form>
    {state.message ? <StatusNotice tone={state.status === 'error' ? 'error' : 'success'} className="mt-3">{state.message}</StatusNotice> : null}
  </div>
}
